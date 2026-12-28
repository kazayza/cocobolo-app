import 'package:flutter/material.dart';
import '../../widgets/app_snackbar.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/navigation/app_navigator.dart';
import '../../providers/auth_provider.dart';
import '../../screens/add_client_screen.dart';
import '../../screens/add_expense_screen.dart';
import '../../screens/add_opportunity_screen.dart';
import '../../screens/cashbox_manual_screen.dart';
import '../../screens/cashbox_summary_screen.dart';
import '../../screens/closure_approval_requests_screen.dart';
import '../../screens/invoice/add_invoice_screen.dart';
import '../../screens/invoice/invoices_list_screen.dart';
import '../../screens/quotation_form_screen.dart';
import '../../screens/complaints_screen.dart';
import '../../screens/delivery_tracking_screen.dart';
import '../../screens/followups_screen.dart';
import '../../screens/global_search_screen.dart';
import '../../screens/attendance_screen.dart';
import '../../screens/add_lead_screen.dart';
import '../../screens/my_profile_screen.dart';
import '../../screens/notifications_screen.dart';
import '../../screens/settings_screen.dart';
import '../../screens/tasks_screen.dart';
import '../../services/notification_service.dart';
import '../../services/permission_service.dart';
import '../../services/update_service.dart';
import '../../services/user_service.dart';
import '../../services/profile_avatar_service.dart';
import '../../services/app_colors.dart';
import 'widgets/profile_sheet.dart';
import '../../core/responsive.dart';
import '../../widgets/app_drawer.dart';

import 'models/home_quick_action.dart';
import 'providers/home_provider.dart';
import 'services/home_service.dart';
import 'widgets/due_list_section.dart';
import 'widgets/upcoming_deliveries_section.dart';
import 'widgets/finance_carousel.dart';
import 'widgets/home_accent.dart';
import 'widgets/home_bottom_nav.dart';
import 'widgets/home_greeting_section.dart';
import 'widgets/home_search_bar.dart';
import 'widgets/home_skeleton.dart';
import 'widgets/home_top_bar.dart';
import 'widgets/week_sales_chart.dart';
import 'widgets/quick_actions_row.dart';
import 'widgets/today_numbers_strip.dart';
import 'widgets/top_task_card.dart';
import 'widgets/staggered_reveal.dart';

/// ─────────────────────────────────────────────────────────────
///  COCOBOLO HOME V2 — "Premium 2026"
///  - هوية Navy × Gold للعلامة التجارية
///  - كل قسم يظهر حسب صلاحيات المستخدم
///  - متجاوبة: موبايل / تابلت / شاشات عريضة
///  - Skeleton loading + دخول متدرج للأقسام
/// ─────────────────────────────────────────────────────────────
class HomeScreenV2 extends StatelessWidget {
  const HomeScreenV2({super.key});

  @override
  Widget build(BuildContext context) {
    final permissions = PermissionService();

    return ChangeNotifierProvider<HomeProvider>(
      create: (_) =>
          HomeProvider(service: HomeService(permissions: permissions)),
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatefulWidget {
  const _HomeView();

  @override
  State<_HomeView> createState() => _HomeViewState();
}

/// مفتاح الـ Scaffold — لفتح القائمة الجانبية من الترويسة
final GlobalKey<ScaffoldState> homeScaffoldKey = GlobalKey<ScaffoldState>();

class _HomeViewState extends State<_HomeView>
    with RouteAware, WidgetsBindingObserver {
  bool _initialized = false;
  bool _showAttendance = false;
  int? _employeeId;
  bool _openingMyProfile = false;
  bool _reminderShown = false;

  /// فحص التحديثات: عند فتح الرئيسية، ثم إعادة فحص عند عودة
  /// التطبيق للمقدمة بعد مرور ساعة على الأقل من آخر فحص.
  /// (الفحص مرة واحدة طوال عمر العملية كان يخفي أي إصدار
  /// يُنشر أثناء بقاء التطبيق مفتوحًا في الخلفية.)
  static DateTime? _lastUpdateCheckAt;

  AuthProvider get _auth => AuthProvider();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // عند اكتشاف الفاحص الدوري إشعارات جديدة نزامن شارة الرئيسية فورًا.
    NotificationService.onUnreadCountMayHaveChanged = _syncUnreadCount;
    // تحميل الصورة الشخصية المحفوظة (حتى لو main.dart قديم في مشروعك)
    ProfileAvatarService().load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // فحص التحديث مستقل عن تحميل الرئيسية: لا ينتظر بياناتها
      // ولا يسقط إن تعثر تحميلها.
      _checkForUpdatesThrottled();
      _initialize();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    if (NotificationService.onUnreadCountMayHaveChanged == _syncUnreadCount) {
      NotificationService.onUnreadCountMayHaveChanged = null;
    }
    super.dispose();
  }

  /// مزامنة عدّاد غير المقروء من الخادم (مصدر الحقيقة الوحيد).
  void _syncUnreadCount() {
    if (!mounted) return;
    context.read<HomeProvider>().refreshUnreadCount();
  }

  /// عودة المستخدم للرئيسية بعد إغلاق شاشة فوقها — أهمها شاشة الإشعارات
  /// (تعليم كمقروء/قراءة الكل) وهدف أي إشعار مفتوح من تنبيه.
  @override
  void didPopNext() {
    _syncUnreadCount();
  }

  /// عودة التطبيق للمقدمة (قد تكون إشعارات قُرئت أو وصلت أثناء الخلفية).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncUnreadCount();
      _checkForUpdatesThrottled();
    }
  }

  Future<void> _initialize() async {
    if (!mounted || _initialized) return;
    _initialized = true;

    final auth = AuthProvider();
    final userId = auth.userId;
    final username = auth.username ?? '';

    if (userId == null) {
      debugPrint('⚠️ HomeScreenV2: userId غير موجود');
      return;
    }

    // ── فحص البصمة: اليوزر عنده موظف مربوط؟ ──────────
    // (employeeId مش بييجي مع اللوجن — بنجيبه من الـ API)
    try {
      final employeeId =
          auth.employeeId ?? await UserService.getEmployeeId(userId);
      final canAttendance =
          PermissionService().canView(FormNames.empAttendance);

      if (employeeId != null) {
        _employeeId = employeeId;
        if (canAttendance && mounted) {
          setState(() => _showAttendance = true);
        }
      }
    } catch (e) {
      debugPrint('⚠️ فشل فحص موظف المستخدم: $e');
    }

    await context.read<HomeProvider>().load(userId: userId, username: username);

    // ✅ بدء فحص الإشعارات الدوري (كل 30 ثانية)
    NotificationService().startPolling(username);

    // ✅ تذكير صباحي ذكي — لو موظف ولم يبصم بعد قبل 10 ص
    _maybeShowAttendanceReminder();
  }

  /// فحص التحديثات — أول مرة عند فتح الرئيسية، ثم عند كل عودة
  /// للمقدمة بشرط مرور ساعة على آخر فحص حتى لا نثقل على GitHub
  /// ولا نزعج المستخدم بحوار متكرر في الجلسة نفسها.
  void _checkForUpdatesThrottled() {
    if (!mounted) return;
    final now = DateTime.now();
    final last = _lastUpdateCheckAt;
    if (last != null && now.difference(last) < const Duration(hours: 1)) {
      return;
    }
    _lastUpdateCheckAt = now;

    // نأجل الفحص شوية عشان الشاشة تظهر الأول والديالوج يجي فوقها
    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted) return;
      UpdateService.checkAndPrompt(context);
    });
  }

  /// تذكير لطيف لتسجيل الحضور (مرة واحدة لكل فتحة هوم)
  void _maybeShowAttendanceReminder() {
    if (!_showAttendance || !mounted) return;

    final now = DateTime.now();
    // قبل 10 صباحاً فقط
    if (now.hour >= 10) return;

    // منع التكرار: نتأكد إن مفيش ديالوج ظاهر
    if (_reminderShown) return;
    _reminderShown = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.fingerprint_rounded,
                color: HomeAccent.teal,
                size: 28,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'تسجيل الحضور',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: const Text(
            'يبدو أنك لم تسجل حضورك اليوم بعد.\nهل تريد التسجيل الآن؟',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('لاحقاً'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: HomeAccent.teal,
                foregroundColor: AppColors.navy,
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                _openAttendance();
              },
              icon: const Icon(Icons.fingerprint_rounded, size: 18),
              label: const Text('تسجيل الآن'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final auth = AuthProvider();
    final userId = auth.userId;
    if (userId == null) return;

    await context.read<HomeProvider>().refresh(
          userId: userId,
          username: auth.username ?? '',
        );
  }

  /// فتح شاشة الحضور (للموظف المرتبط)
  void _openAttendance() {
    final auth = AuthProvider();
    if (auth.userId == null) return;

    navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => AttendanceScreen(
          userId: auth.userId!,
          username: auth.username ?? '',
        ),
      ),
    );
  }

  void _handleQuickAction(HomeQuickAction action) {
    switch (action.action) {
      case 'attendance':
        _openAttendance();
        break;

      case 'add_client':
        _navigateTo(AddClientScreen(username: _auth.username ?? 'Unknown'));
        break;

      case 'add_lead':
        // مباشرة لشاشة إضافة ليد يدوي (أسرع للمستخدم)
        _navigateTo(
          AddLeadScreen(
            userId: _auth.userId,
            username: _auth.username ?? 'Unknown',
          ),
        );
        break;

      case 'add_opportunity':
        _navigateTo(
          AddOpportunityScreen(
            userId: _auth.userId!,
            username: _auth.username ?? 'Unknown',
          ),
        );
        break;

      case 'add_expense':
        _navigateTo(AddExpenseScreen(username: _auth.username ?? 'Unknown'));
        break;
      case 'add_quotation':
        _navigateTo(
          QuotationFormScreen(
            userId: _auth.userId!,
            username: _auth.username ?? 'Unknown',
          ),
        );
        break;

      case 'add_task':
        _navigateTo(
          TasksScreen(
            userId: _auth.userId!,
            username: _auth.username ?? 'Unknown',
          ),
        );
        break;

      case 'add_complaint':
        _navigateTo(
          ComplaintsScreen(
            userId: _auth.userId!,
            username: _auth.username ?? 'Unknown',
          ),
        );
        break;

      case 'delivery_tracking':
        _navigateTo(
          DeliveryTrackingScreen(
            userId: _auth.userId!,
            username: _auth.username ?? 'Unknown',
          ),
        );
        break;

      case 'follow_ups':
        _navigateTo(
          FollowUpsScreen(
            userId: _auth.userId!,
            username: _auth.username ?? 'Unknown',
          ),
        );
        break;

      default:
        AppSnackbar.show(navigatorKey.currentContext!, 'الإجراء غير مدعوم بعد: ${action.action}', type: AppSnackType.error);
    }
  }

  void _navigateTo(Widget screen) {
    final auth = AuthProvider();
    if (auth.userId == null) {
      AppSnackbar.show(navigatorKey.currentContext!, 'جلسة المستخدم غير صالحة. الرجاء تسجيل الدخول مرة أخرى.', type: AppSnackType.error);
      return;
    }
    navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => screen));
  }

  /// الضغط على صورة المستخدم في الرئيسية يفتح بطاقة الملف
  /// السريعة القديمة بكل خياراتها، وفيها «ملفي» والإعدادات.
  void _openProfileSheet() {
    final sheetContext = homeScaffoldKey.currentContext ?? context;
    ProfileSheet.show(
      sheetContext,
      onMyProfile: () => _openMyProfile(),
    );
  }

  /// فتح «ملفي» من بطاقة الملف السريعة.
  /// بوابته نفس بوابة مدخل الدرج: حساب مرتبط بموظف فقط. رقم
  /// الموظف قد لا يصل مع تسجيل الدخول، لذلك نتحقق منه عند
  /// الحاجة قبل الفتح، وغير المرتبط يرى سببًا واضحًا بدل شاشة فارغة.
  Future<void> _openMyProfile() async {
    if (_openingMyProfile) return;
    _openingMyProfile = true;
    try {
      final auth = AuthProvider();
      final userId = auth.userId;
      if (userId == null) {
        final context = navigatorKey.currentContext;
        if (context != null) {
          AppSnackbar.show(
            context,
            'جلسة المستخدم غير صالحة. الرجاء تسجيل الدخول مرة أخرى.',
            type: AppSnackType.error,
          );
        }
        return;
      }

      var employeeId =
          _employeeId ?? auth.employeeId ?? PermissionService().employeeId;
      employeeId ??= await UserService.getEmployeeId(userId);
      if (!mounted) return;
      _employeeId = employeeId;

      if (employeeId == null) {
        AppSnackbar.show(
          context,
          'حسابك غير مرتبط بموظف، لذلك لا يمكن فتح «ملفي».',
          type: AppSnackType.warning,
        );
        return;
      }

      await navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => MyProfileScreen(
            userId: userId,
            username: auth.username ?? '',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'تعذر التحقق من ارتباط الحساب بموظف. حاول مرة أخرى.',
        type: AppSnackType.error,
      );
    } finally {
      _openingMyProfile = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final homeProvider = context.watch<HomeProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // ── تحميل أولي: سكلتون متلألئ ─────────────────────────
    if (homeProvider.isLoading && !homeProvider.hasData) {
      return const Scaffold(body: SafeArea(child: HomeSkeleton()));
    }

    // ── خطأ أولي ──────────────────────────────────────────
    if (homeProvider.hasError && !homeProvider.hasData) {
      return _ErrorView(provider: homeProvider);
    }

    final auth = AuthProvider();

    return Scaffold(
      key: homeScaffoldKey,
      backgroundColor: AppColors.classicBg(isDark),
      drawer: AppDrawer(
        userId: auth.userId ?? 0,
        username: auth.username ?? '',
        fullName: auth.fullName,
        currentRoute: 'home',
      ),
      bottomNavigationBar: HomeBottomNav(
        onMore: _openMenuPlaceholder,
        onCreate: HomeBottomNav.hasAnyCreatePermission(PermissionService())
            ? _openCreateSheet
            : null,
        middleItems: _middleNavItems(),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: AppColors.classicGold(isDark),
          backgroundColor: AppColors.classicCard(isDark),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (homeProvider.isOffline)
                SliverToBoxAdapter(child: _OfflineBanner(onRetry: _refresh)),
              // ترتيب الصورة المرجعية: هيدر كحلي، ترحيب، بحث،
              // مهام اليوم، مؤشرات، تسليمات، إجراءات سريعة،
              // مستحقات، خزينة، مبيعات الأسبوع.
              SliverToBoxAdapter(
                child: StaggeredReveal(
                  index: 0,
                  child: HomeTopBar(
                  onNotificationPressed: _openNotificationsPlaceholder,
                  onAvatarTap: _openProfileSheet,
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: StaggeredReveal(index: 1, child: HomeGreetingSection()),
              ),
              SliverToBoxAdapter(
                child: StaggeredReveal(
                  index: 2,
                  child: HomeSearchBar(onTap: _openSearchPlaceholder),
                ),
              ),
              SliverToBoxAdapter(
                child: StaggeredReveal(
                  index: 3,
                  child: TopTaskCard(
                  onOpenFollowUps: _openFollowUps,
                  onOpenTasks: _openTasks,
                  onOpenApprovals: _openApprovals,
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: StaggeredReveal(index: 4, child: TodayNumbersStrip()),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  Responsive.horizontalPadding(context),
                  4,
                  Responsive.horizontalPadding(context),
                  0,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    const StaggeredReveal(
                      index: 5,
                      child: UpcomingDeliveriesSection(),
                    ),
                    const SizedBox(height: 20),
                    StaggeredReveal(
                      index: 6,
                      child: QuickActionsRow(
                        onAction: _handleQuickAction,
                        onMore: _openMenuPlaceholder,
                        employeeId: _employeeId,
                      ),
                    ),
                  ]),
                ),
              ),
              SliverToBoxAdapter(
                child: StaggeredReveal(
                  index: 7,
                  child: DueListSection(
                  onOpenApprovals: _openApprovals,
                  onOpenTasks: _openTasks,
                  onOpenAttendance: _openAttendance,
                  showAttendance: _showAttendance,
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  Responsive.horizontalPadding(context),
                  20,
                  Responsive.horizontalPadding(context),
                  24,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    const StaggeredReveal(
                      index: 8,
                      child: FinanceCarousel(),
                    ),
                    const SizedBox(height: 20),
                    const StaggeredReveal(
                      index: 9,
                      child: WeekSalesChart(),
                    ),
                    const SizedBox(height: 16),
                    _LastUpdated(provider: homeProvider),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// فتح المتابعات (أولوية بطاقة أهم مهمة اليوم)
  void _openFollowUps() {
    final auth = AuthProvider();
    if (auth.userId == null) return;
    _navigateTo(
      FollowUpsScreen(userId: auth.userId!, username: auth.username ?? ''),
    );
  }

  /// فتح التكليفات
  void _openTasks() {
    final auth = AuthProvider();
    if (auth.userId == null) return;
    _navigateTo(
      TasksScreen(userId: auth.userId!, username: auth.username ?? ''),
    );
  }

  /// فتح طلبات الاعتماد
  void _openApprovals() {
    final auth = AuthProvider();
    if (auth.userId == null) return;
    _navigateTo(
      ClosureApprovalRequestsScreen(
        userId: auth.userId!,
        username: auth.username ?? '',
      ),
    );
  }

  /// الخانتان الوسطيان في شريط التنقل السفلي حسب دور المستخدم:
  /// البائع ← المبيعات ومهامي؛ المحاسب ← المالية ومهامي.
  List<HomeNavItem> _middleNavItems() {
    final p = PermissionService();
    final auth = AuthProvider();
    final items = <HomeNavItem>[];

    if (p.canSeeAllSales || p.canView(FormNames.partiesInvoices)) {
      items.add(
        HomeNavItem(
          label: 'المبيعات',
          icon: Icons.point_of_sale_rounded,
          onTap: () {
            if (auth.userId == null) return;
            _navigateTo(
              SalesInvoicesScreen(
                userId: auth.userId!,
                username: auth.username ?? '',
              ),
            );
          },
        ),
      );
    } else if (p.canSeeAllAccounts || p.canView(FormNames.cashBoxDashboard)) {
      items.add(
        HomeNavItem(
          label: 'المالية',
          icon: Icons.account_balance_rounded,
          onTap: () {
            _navigateTo(
              CashboxSummaryScreen(username: auth.username ?? ''),
            );
          },
        ),
      );
    }

    if (p.canView(FormNames.dailyTasks)) {
      items.add(
        HomeNavItem(
          label: 'مهامي',
          icon: Icons.check_circle_outline_rounded,
          onTap: () {
            if (auth.userId == null) return;
            _navigateTo(
              TasksScreen(userId: auth.userId!, username: auth.username ?? ''),
            );
          },
        ),
      );
    }

    return items;
  }

  /// قائمة الإنشاء من زر «+» — مصفّاة بصلاحيات المستخدم فقط
  void _openCreateSheet() {
    final p = PermissionService();
    final auth = AuthProvider();
    final context = navigatorKey.currentContext;
    if (context == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final entries = <_CreateEntry>[
      if (p.canAdd(FormNames.partiesInvoices) && auth.userId != null)
        _CreateEntry(
          label: 'فاتورة',
          icon: Icons.receipt_long_rounded,
          screen: AddInvoiceScreen(
            userId: auth.userId!,
            username: auth.username ?? '',
          ),
        ),
      if (p.canAdd(FormNames.quotationsList) && auth.userId != null)
        _CreateEntry(
          label: 'عرض سعر',
          icon: Icons.request_quote_rounded,
          screen: QuotationFormScreen(
            userId: auth.userId!,
            username: auth.username ?? '',
          ),
        ),
      if (p.canAdd(FormNames.leadsCrm))
        _CreateEntry(
          label: 'عميل محتمل',
          icon: Icons.person_add_alt_rounded,
          screen: AddLeadScreen(
            userId: auth.userId,
            username: auth.username ?? '',
          ),
        ),
      if (p.canAdd(FormNames.expensesAdd))
        _CreateEntry(
          label: 'مصروف',
          icon: Icons.account_balance_wallet_rounded,
          screen: AddExpenseScreen(username: auth.username ?? ''),
        ),
      if (p.canAdd(FormNames.dailyTasks) && auth.userId != null)
        _CreateEntry(
          label: 'تكليف',
          icon: Icons.add_task_rounded,
          screen: TasksScreen(
            userId: auth.userId!,
            username: auth.username ?? '',
          ),
        ),
      if (p.canView(FormNames.cashBoxDashboard))
        _CreateEntry(
          label: 'سند قبض / دفع',
          icon: Icons.payments_rounded,
          screen: CashboxManualScreen(
            userId: auth.userId,
            username: auth.username ?? '',
          ),
        ),
    ];

    if (entries.isEmpty) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.classicCard(isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.classicBorder(isDark),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'إنشاء جديد',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(height: 10),
              for (final entry in entries)
                ListTile(
                  leading: Icon(
                    entry.icon,
                    color: AppColors.classicGold(isDark),
                  ),
                  title: Text(
                    entry.label,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _navigateTo(entry.screen);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// عنصر في قائمة الإنشاء
class _CreateEntry {
  final String label;
  final IconData icon;
  final Widget screen;

  const _CreateEntry({
    required this.label,
    required this.icon,
    required this.screen,
  });
}

// ── ربط جرس الإشعارات ──────────────────────────────────────
// (دوال عامة حتى نستخدمها داخل const widget — الـ tear-off للدوال العامة ثابت)
void _openNotificationsPlaceholder() {
  final auth = AuthProvider();
  if (auth.userId == null) return;

  navigatorKey.currentState?.push(
    MaterialPageRoute(
      builder: (_) =>
          NotificationsScreen(userId: auth.userId!, username: auth.username),
    ),
  );
}

// ── فتح القائمة الجانبية (Drawer) ──────────────────────────
void _openMenuPlaceholder() {
  homeScaffoldKey.currentState?.openDrawer();
}

// ── فتح الإعدادات (فيها تغيير كلمة المرور) ─────────────────
void _openSettingsPlaceholder() {
  final auth = AuthProvider();
  if (auth.userId == null) return;

  navigatorKey.currentState?.push(
    MaterialPageRoute(
      builder: (_) => SettingsScreen(
        userId: auth.userId!,
        username: auth.username ?? '',
        fullName: auth.fullName,
      ),
    ),
  );
}

// ── فتح البحث الشامل ────────────────────────────────────────
void _openSearchPlaceholder() {
  navigatorKey.currentState?.push(
    MaterialPageRoute(builder: (_) => const GlobalSearchScreen()),
  );
}

class _OfflineBanner extends StatelessWidget {
  final Future<void> Function() onRetry;

  const _OfflineBanner({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // نص التحذير: درجة ليلية فاتحة داكنًا وذهبي غامق فاتحًا حتى
    // يبقى مقروءًا على الصبغة الفاتحة في الوضعين.
    final ink = isDark ? AppColors.warningLight : AppColors.goldDark;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningLight.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: AppColors.warningLight.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, color: ink, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'أنت غير متصل الآن — البيانات المعروضة قد تكون قديمة',
              style: TextStyle(color: ink, fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text(
              'إعادة المحاولة',
              style: TextStyle(
                color: ink,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LastUpdated extends StatelessWidget {
  final HomeProvider provider;

  const _LastUpdated({required this.provider});

  @override
  Widget build(BuildContext context) {
    final t = provider.lastUpdated;
    if (t == null) return const SizedBox.shrink();

    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');

    return Center(
      child: Text(
        'آخر تحديث: $h:$m',
        style: TextStyle(
          fontSize: 11,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final HomeProvider provider;

  const _ErrorView({required this.provider});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: AppColors.classicError(isDark).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cloud_off_rounded,
                  size: 42,
                  color: AppColors.classicError(isDark),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'فشل تحميل البيانات',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                provider.errorMessage ?? 'حدث خطأ غير معروف',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: HomeAccent.accent,
                  foregroundColor: AppColors.navy,
                ),
                onPressed: () {
                  final auth = AuthProvider();
                  if (auth.userId != null) {
                    provider.retry(
                      userId: auth.userId!,
                      username: auth.username ?? '',
                    );
                  }
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
///  زر القائمة العائم القابل للسحب (الرئيسية فقط)
///  - أيقونة: شبكة نقاط ذهبية 2×2 مرسومة بتدرّج ذهبي على قرص كحلي.
///  - حركة: ظهور نابض (مقياس + شفافية) بعد استقرار الرئيسية بقليل،
///    ونبض خفيف جدًا لحلقة ذهبية حوله (يتوقف أثناء اللمس/السحب)،
///    وانضغاط عند الضغط، وارتفاع طفيف عند السحب، والتصاق بالحافة
///    بمنحنى نابض (تجاوز بسيط مقيّد بحدود الطبقة).
///  - نقرة: فتح القائمة الجانبية بنفس آلية زر الترويسة.
///  - سحب: نقل الزر، وبحدّ حركة (6px) ينفصل السحب عن النقرة.
///  - عند الإفلات: يلتصق بأقرب حافة أفقية (12px)، ويبقى موضعه
///    العمودي كما أُفلت (مقيّدًا بحدود المنطقة الآمنة).
///  - الموضع محفوظ ككسور نسبية في SharedPreferences حتى يصمد
///    أمام اختلاف مقاس الشاشة أو تدويرها.
/// ─────────────────────────────────────────────────────────────
class _DraggableDrawerButton extends StatefulWidget {
  const _DraggableDrawerButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_DraggableDrawerButton> createState() => _DraggableDrawerButtonState();
}

class _DraggableDrawerButtonState extends State<_DraggableDrawerButton>
    with TickerProviderStateMixin {
  static const double _size = 56;
  static const double _edgeMargin = 12;
  static const double _bottomMargin = 24;
  static const double _dragSlop = 6;
  static const String _prefsX = 'home_drawer_fab_x';
  static const String _prefsY = 'home_drawer_fab_y';

  /// كسرا الموضع المحفوظان (يسار الزر وعلاه كنسبة من أقصى إزاحة)
  double? _fx;
  double? _fy;
  bool _loaded = false;

  /// آخر مقاس معروف لطبقة الزر (يُحدّث من LayoutBuilder كل بناء)
  Size _area = Size.zero;

  /// موضع مباشر أثناء السحب أو انزلاق الالتصاق؛ null = من الكسور
  Offset? _live;
  Offset _downGlobal = Offset.zero;
  Offset _startPos = Offset.zero;
  bool _dragging = false;
  bool _pressed = false;

  late final AnimationController _snapController;
  Animation<Offset>? _snapAnimation;

  /// ظهور نابض عند استقرار الرئيسية + نبض الحلقة الهادئ بعده
  late final AnimationController _entranceController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..addListener(() {
        final anim = _snapAnimation;
        if (anim != null && mounted) {
          final maxX = _area.width - _size;
          final maxY = _area.height - _size;
          final v = anim.value;
          // تقييد التجاوز النابض داخل الطبقة: يضغط الزر في الحافة
          // ثم يرتدّ إلى هامشه دون أن يغادر الشاشة أبدًا
          setState(() {
            _live = Offset(
              maxX > 0 ? v.dx.clamp(0.0, maxX) : v.dx,
              maxY > 0 ? v.dy.clamp(0.0, maxY) : v.dy,
            );
          });
        }
      });
    _snapController.addStatusListener((status) {
      if (status == AnimationStatus.completed) _settleSnap();
    });
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _entranceController.addStatusListener((status) {
      if (status == AnimationStatus.completed) _resumePulse();
    });
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _pulseAnim = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    );
    _restore();
  }

  @override
  void dispose() {
    _snapController.dispose();
    _entranceController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  /// النبض يعمل فقط في السكون: يبدأ بعد اكتمال الظهور، ويتوقف مع
  /// أي لمس أو سحب، ويستأنف بعد الاستقرار
  void _resumePulse() {
    if (_entranceController.isCompleted &&
        !_dragging &&
        !_pressed &&
        !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _fx = prefs.getDouble(_prefsX);
      _fy = prefs.getDouble(_prefsY);
      _loaded = true;
    });
    // الظهور النابض يتأخر قليلًا عن استقرار محتوى الرئيسية
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted && !_entranceController.isCompleted) {
        _entranceController.forward();
      }
    });
  }

  Future<void> _persist(Offset pos, double maxX, double maxY) async {
    final fx = maxX > 0 ? (pos.dx / maxX).clamp(0.0, 1.0) : 0.0;
    final fy = maxY > 0 ? (pos.dy / maxY).clamp(0.0, 1.0) : 0.0;
    _fx = fx;
    _fy = fy;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefsX, fx);
    await prefs.setDouble(_prefsY, fy);
  }

  /// الموضع الحالي (أعلى-يسار الزر) داخل طبقة بمقاس [area]
  Offset _positionFor(Size area) {
    if (_live != null) return _live!;
    final maxX = area.width - _size;
    final maxY = area.height - _size;
    if (maxX <= 0 || maxY <= 0) return Offset.zero;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // الافتراضي: ملتصق بحافة البداية (جهة فتح القائمة) وقريب من الأسفل
    final fx = _fx ?? (rtl ? (maxX - _edgeMargin) / maxX : _edgeMargin / maxX);
    final fy = _fy ?? (maxY - _bottomMargin) / maxY;
    return Offset(
      (fx * maxX).clamp(0.0, maxX),
      (fy * maxY).clamp(0.0, maxY),
    );
  }

  void _handleDown(PointerDownEvent event) {
    _snapController.stop();
    _snapAnimation = null;
    _pulseController.stop();
    _startPos = _positionFor(_area);
    _live = _startPos;
    _downGlobal = event.position;
    _dragging = false;
    setState(() => _pressed = true);
  }

  void _handleMove(PointerMoveEvent event) {
    final delta = event.position - _downGlobal;
    if (!_dragging && delta.distance <= _dragSlop) return;
    _dragging = true;
    final maxX = _area.width - _size;
    final maxY = _area.height - _size;
    if (maxX <= 0 || maxY <= 0) return;
    final next = _startPos + delta;
    setState(() {
      _live = Offset(
        next.dx.clamp(0.0, maxX),
        next.dy.clamp(0.0, maxY),
      );
    });
  }

  void _handleUp(PointerUpEvent event) {
    setState(() => _pressed = false);
    if (!_dragging) {
      _live = null;
      _resumePulse();
      widget.onTap();
      return;
    }
    _dragging = false;
    _snapToEdge();
  }

  void _handleCancel(PointerCancelEvent event) {
    setState(() => _pressed = false);
    if (_dragging) {
      _dragging = false;
      _snapToEdge();
    } else {
      _resumePulse();
    }
  }

  /// الالتصاق بأقرب حافة أفقية مع بقاء الموضع العمودي كما أُفلت
  void _snapToEdge() {
    final maxX = _area.width - _size;
    final maxY = _area.height - _size;
    if (maxX <= 0 || maxY <= 0) return;
    final pos = _live ?? _positionFor(_area);
    final targetX = (pos.dx + _size / 2) <= _area.width / 2
        ? _edgeMargin
        : maxX - _edgeMargin;
    final target = Offset(targetX, pos.dy.clamp(0.0, maxY));
    _snapAnimation = Tween<Offset>(begin: pos, end: target).animate(
      CurvedAnimation(
        parent: _snapController,
        curve: const Cubic(0.25, 1.3, 0.45, 1),
      ),
    );
    _snapController.forward(from: 0);
  }

  /// بعد اكتمال الالتصاق: طيّ الموضع في الكسور وحفظه واستئناف النبض
  void _settleSnap() {
    final anim = _snapAnimation;
    if (anim == null) return;
    final maxX = _area.width - _size;
    final maxY = _area.height - _size;
    final end = anim.value;
    _snapAnimation = null;
    _live = null;
    if (maxX > 0 && maxY > 0) {
      _persist(end, maxX, maxY);
    }
    if (mounted) setState(() {});
    _resumePulse();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          _area = Size(constraints.maxWidth, constraints.maxHeight);
          // حتى تُقرأ التفضيلات لا يظهر الزر (وميض موضع خاطئ ممنوع)
          if (!_loaded) return const SizedBox.shrink();
          final pos = _positionFor(_area);
          final interactionScale = _dragging ? 1.08 : (_pressed ? 0.92 : 1.0);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: pos.dx,
                top: pos.dy,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _handleDown,
                  onPointerMove: _handleMove,
                  onPointerUp: _handleUp,
                  onPointerCancel: _handleCancel,
                  child: AnimatedBuilder(
                    animation: _entranceController,
                    builder: (context, child) {
                      final t = _entranceController.value;
                      final scale = Curves.easeOutBack.transform(t);
                      final opacity =
                          Curves.easeOut.transform(t.clamp(0.0, 1.0));
                      return Opacity(
                        opacity: opacity,
                        child: Transform.scale(scale: scale, child: child),
                      );
                    },
                    child: AnimatedScale(
                      scale: interactionScale,
                      duration: const Duration(milliseconds: 150),
                      curve: Curves.easeOut,
                      child: Semantics(
                        button: true,
                        label: 'فتح القائمة الجانبية',
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            // هالة النبض الذهبية الهادئة حول القرص
                            AnimatedBuilder(
                              animation: _pulseAnim,
                              builder: (context, _) {
                                final v = _pulseAnim.value;
                                return Transform.scale(
                                  scale: 1 + 0.11 * v,
                                  child: Container(
                                    width: _size,
                                    height: _size,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.gold
                                            .withValues(alpha: 0.45 * (1 - v)),
                                        width: 1.6,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            AnimatedContainer(
                              key: const ValueKey('home_drawer_fab'),
                              width: _size,
                              height: _size,
                              duration: const Duration(milliseconds: 150),
                              decoration: BoxDecoration(
                                // داكنًا سطح كحلي أفتح من الخلفية حتى
                                // ينفصل القرص عنها مع بقاء الحد الذهبي
                                color: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? AppColors.classicCard(true)
                                    : AppColors.navy,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.gold,
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.navyDark.withValues(
                                      alpha: _dragging ? 0.5 : 0.35,
                                    ),
                                    blurRadius: _dragging ? 20 : 12,
                                    offset: Offset(0, _dragging ? 8 : 4),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: CustomPaint(
                                  size: const Size.square(23),
                                  painter: _GoldDotsPainter(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// شبكة نقاط ذهبية 2×2 بحواف مستديرة وبتدرّج ذهبي قطري — علامة
/// الزر العائم بدل رمز القائمة التقليدي
class _GoldDotsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final dot = size.width * 0.38;
    final gap = size.width * 0.24;
    final radius = Radius.circular(dot * 0.34);
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [AppColors.goldLight, AppColors.gold],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Offset.zero & size);
    for (final dx in [0.0, dot + gap]) {
      for (final dy in [0.0, dot + gap]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(dx, dy, dot, dot),
            radius,
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
