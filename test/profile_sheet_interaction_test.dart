// اختبار تفاعل حقيقي: الضغط على الصورة الشخصية في الترويسة
// يجب أن يفتح بطاقة الملف السريعة (Bottom Sheet) — لا شاشة الإعدادات.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:cocobolo_app/features/home/providers/home_provider.dart';
import 'package:cocobolo_app/features/home/services/home_service.dart';
import 'package:cocobolo_app/features/home/widgets/home_top_bar.dart';
import 'package:cocobolo_app/features/home/widgets/profile_avatar.dart';
import 'package:cocobolo_app/features/home/widgets/profile_sheet.dart';
import 'package:cocobolo_app/providers/auth_provider.dart';
import 'package:cocobolo_app/services/permission_service.dart';

class _FakeHomeProvider extends HomeProvider {
  _FakeHomeProvider()
      : super(service: HomeService(permissions: PermissionService()));

  @override
  Map<String, dynamic> get summary => const {
        'salesToday': 18200,
        'newClientsToday': 6,
        'openOpportunities': 9,
      };

  @override
  bool get isLoading => false;

  @override
  bool get hasData => true;

  @override
  int get unreadCount => 7;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final regular = File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync();
    final loader = FontLoader('Cairo')
      ..addFont(Future.value(ByteData.view(regular.buffer)));
    await loader.load();

    PermissionService().initialize(
      user: const {
        'UserID': 1,
        'Username': 'ahmed',
        'FullName': 'أحمد الرفاعي',
        'Role': 'Admin',
      },
      permissions: const {},
    );
    AuthProvider().login(
      userId: 1,
      username: 'ahmed',
      fullName: 'أحمد الرفاعي',
      role: 'Admin',
      token: 'interaction',
    );
  });

  testWidgets('avatar tap opens the profile bottom sheet', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // نفس طوبولوجيا التطبيق الحقيقي: الـ Provider داخل الصفحة
    // (تحت الـ Navigator) وليس فوق MaterialApp — وهذا ما كان يخفي
    // ProviderNotFoundException قبل الإصلاح.
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeData(useMaterial3: true, fontFamily: 'Cairo'),
        home: ChangeNotifierProvider<HomeProvider>.value(
          value: _FakeHomeProvider(),
          child: Scaffold(
            body: Builder(
              builder: (context) => HomeTopBar(
                onNotificationPressed: () {},
                // نفس ربط الشاشة الحقيقية: الضغط على الصورة يفتح البطاقة
                onAvatarTap: () => ProfileSheet.show(context),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // قبل الضغط: لا توجد بطاقة
    expect(find.byType(ProfileSheet), findsNothing);

    await tester.tap(find.descendant(
      of: find.byType(HomeTopBar),
      matching: find.byType(ProfileAvatar),
    ));
    await tester.pumpAndSettle();

    // بعد الضغط: البطاقة ظاهرة بمحتواها
    expect(find.byType(ProfileSheet), findsOneWidget);
    expect(find.text('أحمد الرفاعي'), findsOneWidget);
    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.text('تسجيل الخروج'), findsOneWidget);
  });
}
