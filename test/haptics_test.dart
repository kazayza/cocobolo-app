// يثبت أن الاهتزاز يُطلَق فعلاً عند الضغط الحقيقي على ودجت الإجراءات
// السريعة وشريط التنقل — عبر اعتراض SystemChannels.platform وتأكيد
// وصول نداء HapticFeedback.vibrate بالمستوى الصحيح.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cocobolo_app/features/home/widgets/home_bottom_nav.dart';
import 'package:cocobolo_app/features/home/widgets/quick_actions_row.dart';
import 'package:cocobolo_app/services/permission_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final hapticCalls = <MethodCall>[];

  setUpAll(() {
    PermissionService().initialize(
      user: const {
        'UserID': 1,
        'Username': 'ahmed',
        'FullName': 'أحمد الرفاعي',
        'Role': 'Admin',
      },
      permissions: const {
        'frm_LeadsCRM': {'canAdd': true},
        'frmQuotationsList': {'canAdd': true},
        'frm_Expenses': {'canAdd': true},
        'frm_GeneralTasks': {'canAdd': true},
        'frmDailyTasks': {'canAdd': true},
      },
    );
  });

  setUp(() {
    hapticCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      hapticCalls.add(call);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  bool firedWith(String type) => hapticCalls.any(
        (c) => c.method == 'HapticFeedback.vibrate' && c.arguments == type,
      );

  testWidgets('quick action tap fires HapticFeedback.mediumImpact',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickActionsRow(onAction: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('عميل جديد'), findsOneWidget);
    await tester.tap(find.text('عميل جديد'));
    await tester.pumpAndSettle();

    expect(
      firedWith('HapticFeedbackType.mediumImpact'),
      isTrue,
      reason: 'Calls: $hapticCalls',
    );
  });

  testWidgets('bottom nav item tap fires selectionClick, center + fires mediumImpact',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: HomeBottomNav(
            onMore: () {},
            onCreate: () {},
            middleItems: [
              HomeNavItem(
                label: 'المبيعات',
                icon: Icons.point_of_sale_rounded,
                onTap: () {},
              ),
              HomeNavItem(
                label: 'مهامي',
                icon: Icons.task_alt_rounded,
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('المبيعات'));
    await tester.pumpAndSettle();
    expect(
      firedWith('HapticFeedbackType.selectionClick'),
      isTrue,
      reason: 'Calls: $hapticCalls',
    );

    hapticCalls.clear();
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(
      firedWith('HapticFeedbackType.mediumImpact'),
      isTrue,
      reason: 'Calls: $hapticCalls',
    );
  });
}
