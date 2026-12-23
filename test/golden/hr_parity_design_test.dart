// Golden rendering of Module K HR parity screens (light + dark).
// Run with:
// flutter test --update-goldens test/golden/hr_parity_design_test.dart
//
// الشاشات تُبنى ببيانات معاينة جاهزة فلا شبكة ولا قاعدة إنتاج.
// خط الشاشات Tajawal عبر google_fonts وقت التشغيل؛ في بيئة
// الاختبار بلا شبكة تُسجَّل عائلة Tajawal من ملف عربي مضمّن
// حتى تبقى اللقطة قابلة للتوليد محليًا عند المالك.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cocobolo_app/providers/auth_provider.dart';
import 'package:cocobolo_app/screens/hr/biometric_processing_screen.dart';
import 'package:cocobolo_app/screens/hr/monthly_reports_screen.dart';
import 'package:cocobolo_app/screens/hr/my_attendance_screen.dart';
import 'package:cocobolo_app/screens/hr/my_exemptions_screen.dart';
import 'package:cocobolo_app/screens/hr/payroll_processing_screen.dart';
import 'package:cocobolo_app/services/app_colors.dart';
import 'package:cocobolo_app/services/permission_service.dart';
import 'package:cocobolo_app/services/theme_service.dart';

Widget _wrap({required bool dark, required Widget child}) {
  final brightness = dark ? Brightness.dark : Brightness.light;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: AppColors.classicBg(dark),
    ),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  );
}

Map<String, dynamic> _payrollPreview() => {
      'month': '2026-12',
      'branchId': 1,
      'branches': [
        {'BranchID': 1, 'BranchName': 'فرع المعرض'},
        {'BranchID': 2, 'BranchName': 'فرع المصنع'},
        {'BranchID': 0, 'BranchName': 'بدون فرع'},
      ],
      'board': [
        {
          'BranchID': 1,
          'BranchName': 'فرع المعرض',
          'ActiveEmployees': 12,
          'CalculatedCount': 10,
          'PendingCount': 8,
          'ApprovedCount': 2,
          'PaidCount': 0,
          'TotalNet': 104000,
          'LatestRunID': 31,
        },
        {
          'BranchID': 0,
          'BranchName': 'بدون فرع',
          'ActiveEmployees': 3,
          'CalculatedCount': 0,
          'PendingCount': 0,
          'ApprovedCount': 0,
          'PaidCount': 0,
          'TotalNet': 0,
          'LatestRunID': null,
        },
      ],
      'rows': [
        {
          'EmployeeID': 7,
          'EmployeeName': 'محمود سامي',
          'Department': 'النجارة',
          'BranchID': 1,
          'BasicSalary': 12000,
          'BonusInPayroll': 500,
          'WorkingDaysInMonth': 24,
          'PresentDays': 22,
          'AbsenceDays': 2,
          'LateMinutesTotal': 96,
          'AbsenceDeduction': 1000,
          'LateDeduction': 100,
          'LoanDeduction': 750,
          'PenaltyDeduction': 250,
          'NetSalary': 10400,
          'HasExistingPayroll': false,
        },
      ],
    };

Map<String, dynamic> _biometricPreview() => {
      'fileName': 'biometric-december.xlsx',
      'importResult': {
        'totalRows': 240,
        'importedCount': 228,
        'skippedCount': 10,
        'errorCount': 2,
        'warnings': ['تم تجاهل بعض الصفوف المكررة داخل الملف نفسه.'],
        'errors': ['كود بصمة غير معروف: 999 بتاريخ 2026/12/20 08:55:00'],
      },
      'preview': {
        'ok': true,
        'dayCount': 7,
        'employeeCount': 25,
        'employeeName': null,
        'lockedPayrollMonths': <String>[],
        'needsPayrollConfirmation': false,
        'message': 'المعاينة: 7 يوم، 25 موظف.',
      },
    };

Map<String, dynamic> _reportsPreview() => {
      'month': '2026-12',
      'tab': 0,
      'branches': [
        {'BranchID': 1, 'BranchName': 'فرع المعرض'},
        {'BranchID': 0, 'BranchName': 'بدون فرع'},
      ],
      'attendance': {
        'rows': [
          {
            'EmployeeID': 7,
            'EmployeeName': 'محمود سامي',
            'Department': 'النجارة',
            'WorkingDays': 24,
            'PresentDays': 22,
            'AbsentDays': 2,
            'LateDays': 3,
            'EarlyLeaveDays': 1,
            'TotalHours': 171.5,
            'AttendancePercentage': 91.7,
            'TotalLateMinutes': 96,
            'TotalPenaltyHours': 2,
          },
        ],
        'totals': {
          'employeeCount': 25,
          'presentDays': 540,
          'absentDays': 35,
          'lateMinutes': 1240,
          'averageAttendancePercentage': 93.5,
        },
      },
      'payroll': {
        'rows': [
          {
            'EmployeeName': 'محمود سامي',
            'Department': 'النجارة',
            'JobTitle': 'نجار',
            'BranchName': 'فرع المعرض',
            'PaymentStatus': 'قيد المراجعة',
            'WorkingDaysInMonth': 24,
            'PresentDays': 22,
            'AbsenceDays': 2,
            'LateMinutesTotal': 96,
            'BasicSalary': 12000,
            'BonusInPayroll': 500,
            'AbsenceDeduction': 1000,
            'LateDeduction': 100,
            'LoanDeduction': 750,
            'PenaltyDeduction': 250,
            'NetSalary': 10400,
            'IsManualAttendance': false,
          },
        ],
        'totals': {
          'basic': 285000,
          'bonus': 7500,
          'absence': 14200,
          'late': 3100,
          'loan': 9800,
          'penalty': 2600,
          'net': 262800,
        },
      },
    };

Map<String, dynamic> _myAttendancePreview() => {
      'month': '2026-12',
      'employee': {
        'EmployeeID': 7,
        'FullName': 'محمود سامي',
        'Department': 'النجارة',
      },
      'statistics': {
        'totalRecords': 24,
        'presentCount': 22,
        'absentCount': 2,
        'lateCount': 3,
        'earlyLeaveCount': 1,
        'totalHours': 171.5,
        'averageHours': 7.8,
        'totalLateMinutes': 96,
        'totalPenaltyHours': 2,
      },
      'rows': [
        {
          'LogDate': '2026-12-21',
          'TimeIn': '08:12:00',
          'TimeOut': '17:05:00',
          'Status': 'متأخر',
          'TotalHours': 8.9,
          'LateMinutes': 12,
          'EarlyLeaveMinutes': 0,
          'PenaltyHours': 0,
        },
        {
          'LogDate': '2026-12-20',
          'TimeIn': '07:58:00',
          'TimeOut': '17:01:00',
          'Status': 'حاضر',
          'TotalHours': 9,
          'LateMinutes': 0,
          'EarlyLeaveMinutes': 0,
          'PenaltyHours': 0,
        },
      ],
    };

Map<String, dynamic> _myExemptionsPreview() => {
      'employee': {'EmployeeID': 7, 'FullName': 'محمود سامي'},
      'counts': {'total': 4, 'pending': 1, 'approved': 2, 'rejected': 1},
      'rows': [
        {
          'ReasonCode': 'مأمورية',
          'ExemptionDate': '2026-12-22',
          'IsFullDay': true,
          'Hours': null,
          'IsDeducted': false,
          'Status': 'Pending',
          'Description': 'قياس موقع العميل',
          'Notes': '',
          'ApprovedBy': '',
        },
        {
          'ReasonCode': 'إذن',
          'ExemptionDate': '2026-12-18',
          'IsFullDay': false,
          'Hours': 2,
          'IsDeducted': true,
          'Status': 'Approved',
          'Description': '',
          'Notes': '',
          'ApprovedBy': 'مدير الموارد البشرية',
        },
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('ar');
    final regular = File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync();
    final bold = File('assets/fonts/Cairo-Bold.ttf').readAsBytesSync();
    for (final family in ['Cairo', 'Tajawal']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(regular.buffer)))
        ..addFont(Future.value(ByteData.view(bold.buffer)));
      await loader.load();
    }
    final engineDir = File(Platform.resolvedExecutable).parent.path;
    final icons = File(
      '$engineDir/../../material_fonts/MaterialIcons-Regular.otf',
    ).readAsBytesSync();
    final iconsLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.buffer)));
    await iconsLoader.load();

    PermissionService().initialize(
      user: const {
        'UserID': 1,
        'Username': 'admin',
        'FullName': 'مدير النظام',
        'Role': 'Admin',
        'employeeID': 7,
      },
      permissions: const {},
    );
    AuthProvider().login(
      userId: 1,
      username: 'admin',
      fullName: 'مدير النظام',
      employeeId: 7,
      role: 'Admin',
      token: 'golden-test-token',
    );
  });

  Future<void> snap(
    WidgetTester tester,
    Widget widget,
    String name, {
    Size size = const Size(412, 1600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(widget);
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byWidget(widget), matchesGoldenFile('$name.png'));
  }

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';

    testWidgets('hr payroll processing $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: PayrollProcessingScreen(
            userId: 1,
            username: 'admin',
            previewData: _payrollPreview(),
          ),
        ),
        'hr_payroll_processing_$suffix',
        size: const Size(412, 1900),
      );
    });

    testWidgets('hr biometric processing $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: BiometricProcessingScreen(
            userId: 1,
            username: 'admin',
            previewData: _biometricPreview(),
          ),
        ),
        'hr_biometric_processing_$suffix',
        size: const Size(412, 1900),
      );
    });

    testWidgets('hr monthly reports $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: MonthlyReportsScreen(
            userId: 1,
            username: 'admin',
            previewData: _reportsPreview(),
          ),
        ),
        'hr_monthly_reports_$suffix',
      );
    });

    testWidgets('hr my attendance $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: MyAttendanceScreen(
            userId: 1,
            username: 'admin',
            previewData: _myAttendancePreview(),
          ),
        ),
        'hr_my_attendance_$suffix',
      );
    });

    testWidgets('hr my exemptions $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: MyExemptionsScreen(
            userId: 1,
            username: 'admin',
            previewData: _myExemptionsPreview(),
          ),
        ),
        'hr_my_exemptions_$suffix',
      );
    });
  }
}
