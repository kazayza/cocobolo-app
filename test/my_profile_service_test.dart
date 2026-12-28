// «ملفي» — حدود القراءة الدفاعية في الفرونت:
// ١) الرقم القومي لا يظهر كاملًا حتى لو وصل كاملًا من الخادم.
// ٢) الرواتب المعتمدة أو المدفوعة فقط، وغيرها يُحذف عند القراءة.
// ٣) الحقول الاختيارية الغائبة لا تُسقط القراءة ولا تُخترع لها قيم.
import 'package:flutter_test/flutter_test.dart';

import 'package:cocobolo_app/services/my_profile_service.dart';

void main() {
  group('تقنيع الرقم القومي', () {
    test('الكامل يُقنَّع ولا يبقى منه إلا آخر أربعة أرقام', () {
      final masked = maskNationalId('29001011234567');
      expect(masked, '••••••••••4567');
      expect(masked!.contains('2900101123'), isFalse);
    });

    test('المقنّع من الخادم يبقى مقنّعًا بنفس الحد', () {
      expect(maskNationalId('**********4567'), '••••••••••4567');
      expect(maskNationalId('2900101*******'), '••••••••••••••');
    });

    test('الفارغ يبقى فارغًا', () {
      expect(maskNationalId(null), isNull);
      expect(maskNationalId('  '), isNull);
    });
  });

  group('فلترة الرواتب', () {
    test('المعتمد والمدفوع فقط يمران', () {
      expect(isApprovedOrPaidSalary({'status': 'معتمد'}), isTrue);
      expect(isApprovedOrPaidSalary({'status': 'مدفوع'}), isTrue);
      expect(isApprovedOrPaidSalary({'status': 'Approved'}), isTrue);
      expect(isApprovedOrPaidSalary({'status': 'Paid'}), isTrue);
      expect(isApprovedOrPaidSalary({'status': 'قيد المراجعة'}), isFalse);
      expect(isApprovedOrPaidSalary({'status': 'غير مدفوع'}), isFalse);
      expect(isApprovedOrPaidSalary({'status': 'مرفوض'}), isFalse);
      expect(isApprovedOrPaidSalary({'status': 'Pending'}), isFalse);
    });
  });

  group('قراءة الرد', () {
    test('المغلف الكامل بالحقول المتفق عليها', () {
      final data = MyProfileData.fromResponse({
        'success': true,
        'data': {
          'employee': {
            'employeeId': 7,
            'employeeCode': 'EMP-7',
            'fullName': 'موظف تجريبي',
            'jobTitle': 'محاسب',
            'department': 'الحسابات',
            'branchName': 'الفرع الرئيسي',
            'managerName': 'مدير تجريبي',
            'hireDate': '2020-01-15',
            'employmentStatus': 'نشط',
            'phone': '01000000000',
            'email': 'emp@example.com',
            // كامل بالخطأ — يجب أن يُقنَّع دفاعيًا
            'nationalIdMasked': '29001011234567',
            'shiftName': 'صباحي',
          },
          'summary': {
            'attendanceDays': 22,
            'absentDays': 1,
            'lateMinutes': 35,
            'pendingRequests': 2,
            'openTasks': 3,
            'latestNetSalary': '9500.50',
            'activeAdvancesTotal': 4000,
            'penaltiesCount': 1,
          },
          'attendance': [
            {'date': '2026-12-01', 'status': 'حاضر'},
          ],
          'requests': [
            {'type': 'إذن', 'status': 'Pending'},
          ],
          'tasks': [
            {'title': 'مهمة تجريبية', 'status': 'open'},
          ],
          'salaries': [
            {'period': '2026-11', 'netSalary': 9500.5, 'status': 'مدفوع'},
            {'period': '2026-12', 'netSalary': 9600, 'status': 'قيد المراجعة'},
          ],
          'advances': [
            {'amount': 4000, 'status': 'Active'},
          ],
          'penalties': [
            {'penaltyType': 'تأخير', 'amount': 100, 'status': 'معتمد'},
          ],
        },
      });

      expect(data.employee.fullName, 'موظف تجريبي');
      expect(data.employee.nationalIdMasked, '••••••••••4567');
      expect(data.summary.attendanceDays, 22);
      expect(data.summary.latestNetSalary, 9500.5);
      expect(data.attendance, hasLength(1));
      expect(data.requests, hasLength(1));
      expect(data.tasks, hasLength(1));
      // راتب قيد المراجعة محذوف، المدفوع وحده باقٍ
      expect(data.salaries, hasLength(1));
      expect(data.advances, hasLength(1));
      expect(data.penalties, hasLength(1));
    });

    test('حقول اختيارية غائبة ومفاتيح PascalCase لا تُسقط القراءة', () {
      final data = MyProfileData.fromResponse({
        'Data': {
          'Employee': {'FullName': 'بدون تفاصيل'},
          'Summary': <String, dynamic>{},
        },
      });
      expect(data.employee.fullName, 'بدون تفاصيل');
      expect(data.employee.nationalIdMasked, isNull);
      expect(data.summary.latestNetSalary, isNull);
      expect(data.attendance, isEmpty);
      expect(data.salaries, isEmpty);
    });

    test('رد فارغ تمامًا يقرأ بلا انهيار', () {
      final data = MyProfileData.fromResponse(<String, dynamic>{});
      expect(data.employee.fullName, isNull);
      expect(data.penalties, isEmpty);
    });
  });
}
