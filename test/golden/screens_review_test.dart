// لقطات مراجعة الهوية: شاشات قائمة فعلًا كما تبدو اليوم (بلا تعديل)
import 'dart:io';

import 'package:cocobolo_app/screens/all_apps_screen.dart';
import 'package:cocobolo_app/screens/clients_screen.dart';
import 'package:cocobolo_app/screens/notifications_screen.dart';
import 'package:cocobolo_app/screens/products_screen.dart';
import 'package:cocobolo_app/services/permission_service.dart';
import 'package:cocobolo_app/services/theme_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'isDarkMode': false});
    HttpOverrides.global = null;

    final fontDir = Directory('assets/fonts');
    for (final name in ['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
      final bytes = await File('${fontDir.path}/$name').readAsBytes();
      final loader = FontLoader('Cairo')..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
    final engineDir = File(Platform.resolvedExecutable).parent.path;
    final iconsBytes = File(
      '$engineDir/../../material_fonts/MaterialIcons-Regular.otf',
    ).readAsBytesSync();
    final icons = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(iconsBytes.buffer)));
    await icons.load();

    await ThemeService().loadTheme();
    PermissionService().initialize(
      user: const {
        'UserID': 1,
        'Username': 'ahmed',
        'FullName': 'أحمد الرفاعي',
        'Role': 'Admin',
      },
      permissions: {
        for (final f in [
          'frm_Parties', 'frm_StockLevels', 'frmQuotationsList',
          'frm_PartiesInvoices', 'frm_ExpensesList', 'frm_GeneralTasks',
          'frmDailyTasks', 'frmInvoiceDeliveryStatus', 'frm_LeadsCRM',
          'frmCashBoxDashboard', 'frm_empAttendance', 'frm_JobOrders',
        ])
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
  });

  Widget wrap({required bool dark, required Widget child}) {
    return MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: DefaultTextStyle(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child,
      ),
    );
  }

  Future<void> snap(
    WidgetTester tester,
    Widget widget,
    String name, {
    Size size = const Size(412, 915),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(widget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byWidget(widget), matchesGoldenFile('$name.png'));
  }

  testWidgets('all apps light', (tester) async {
    await snap(
      tester,
      wrap(dark: false, child: const AllAppsScreen(userId: 1, username: 'ahmed')),
      'review_allapps_light',
    );
  });

  testWidgets('products light', (tester) async {
    await snap(
      tester,
      wrap(dark: false, child: const ProductsScreen(userId: 1, username: 'ahmed')),
      'review_products_light',
    );
  });

  testWidgets('notifications light', (tester) async {
    await snap(
      tester,
      wrap(dark: false, child: const NotificationsScreen(userId: 1)),
      'review_notifications_light',
    );
  });

  testWidgets('clients light', (tester) async {
    await snap(
      tester,
      wrap(dark: false, child: const ClientsScreen(userId: 1, username: 'ahmed')),
      'review_clients_light',
    );
  });
}
