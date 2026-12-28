// بوابات الأمان الثلاث (وحدة G) في التطبيق — مرآة بوابات الخادم:
// ١) الراتب الأساسي: Admin أو frm_EmployeeBasicSalary:View فقط.
// ٢) سعر بيع المنتج: الأدوار الستة فقط، والمصنع أبدًا.
// ٣) العمولات: مطالبات frm_Commissions الأربع وAdmin، بلا أدوار.
import 'package:flutter_test/flutter_test.dart';

import 'package:cocobolo_app/services/permission_service.dart';

void _init(String role, {List<String> claims = const []}) {
  PermissionService().initialize(
    user: {'UserID': 1, 'Username': 'u', 'FullName': 'u', 'Role': role},
    permissions: const {},
    claims: claims,
  );
}

void main() {
  final perms = PermissionService();

  group('الراتب الأساسي', () {
    test('Admin وحامل المطالبة فقط', () {
      _init('Admin');
      expect(perms.canViewEmployeeBasicSalary, isTrue);
      _init('Sales', claims: ['frm_EmployeeBasicSalary:View']);
      expect(perms.canViewEmployeeBasicSalary, isTrue);
      for (final role in ['HrManager', 'AccountManager', 'GeneralManager', 'Sales']) {
        _init(role);
        expect(perms.canViewEmployeeBasicSalary, isFalse, reason: role);
      }
      _init('Sales', claims: ['frm_Payroll:View']);
      expect(perms.canViewEmployeeBasicSalary, isFalse);
    });
  });

  group('سعر بيع المنتج', () {
    test('الأدوار الستة حصرًا', () {
      for (final role in [
        'Admin', 'Sales', 'SalesManager', 'GeneralManager',
        'Account', 'Accountant', 'AccountManager',
      ]) {
        _init(role);
        expect(perms.canViewProductSalePrice, isTrue, reason: role);
        expect(perms.canSeePriceListSalePrices, isTrue, reason: role);
      }
      for (final role in [
        'factory', 'FactoryManager', 'ProductionManager',
        'HrManager', 'Warehouse', 'CustomerService',
      ]) {
        _init(role);
        expect(perms.canViewProductSalePrice, isFalse, reason: role);
        expect(perms.canSeePriceListSalePrices, isFalse, reason: role);
        expect(perms.canSeeSaleOnlyProductPricing, isFalse, reason: role);
      }
    });

    test('البيع فقط للمبيعات ومديرها والمدير العام', () {
      for (final role in ['Sales', 'SalesManager', 'GeneralManager']) {
        _init(role);
        expect(perms.canSeeSaleOnlyProductPricing, isTrue, reason: role);
      }
      _init('Admin');
      expect(perms.canSeeSaleOnlyProductPricing, isFalse);
      expect(perms.canSeeFullProductPricing, isTrue);
    });
  });

  group('العمولات', () {
    test('بلا مطالبة لا رؤية ولا كتابة ولو مديرًا', () {
      for (final role in ['AccountManager', 'HrManager', 'GeneralManager', 'Sales']) {
        _init(role);
        expect(perms.canViewCommissions, isFalse, reason: role);
        expect(perms.canAddCommissions, isFalse, reason: role);
        expect(perms.canApproveCommissions, isFalse, reason: role);
        expect(perms.canDeleteCommissions, isFalse, reason: role);
      }
    });

    test('كل فعل بمطالبتها وAdmin يمر من الكل', () {
      _init('Sales', claims: ['frm_Commissions:View']);
      expect(perms.canViewCommissions, isTrue);
      expect(perms.canAddCommissions, isFalse);
      expect(perms.canApproveCommissions, isFalse);
      expect(perms.canDeleteCommissions, isFalse);

      _init('Sales', claims: ['frm_Commissions:Add']);
      expect(perms.canAddCommissions, isTrue);
      expect(perms.canApproveCommissions, isFalse);

      _init('Sales', claims: ['frm_Commissions:Edit']);
      expect(perms.canApproveCommissions, isTrue);
      expect(perms.canDeleteCommissions, isFalse);

      _init('Sales', claims: ['frm_Commissions:Delete']);
      expect(perms.canDeleteCommissions, isTrue);
      expect(perms.canApproveCommissions, isFalse);

      _init('Admin');
      expect(perms.canViewCommissions, isTrue);
      expect(perms.canAddCommissions, isTrue);
      expect(perms.canApproveCommissions, isTrue);
      expect(perms.canDeleteCommissions, isTrue);
    });
  });

  group('متابعة الصيانة', () {
    test('HrOperation يعرض فقط ليفتح إشعاره: لا إنشاء ولا انتقال', () {
      _init('HrOperation');
      expect(perms.canViewMaintenance, isTrue);
      expect(perms.canCreateMaintenanceOrder, isFalse);
      expect(perms.canTransitionMaintenance, isFalse);
    });
  });
}
