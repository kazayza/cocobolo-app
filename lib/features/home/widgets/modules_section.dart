import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../providers/auth_provider.dart';
import '../../../screens/reports/crm_dashboard_screen.dart';
import '../../../screens/employees_screen.dart';
import '../../../screens/financial_reports_screen.dart';
import '../../../screens/inventory/stock_levels_screen.dart';
import '../../../services/app_colors.dart';
import '../../../services/permission_service.dart';
import '../providers/home_provider.dart';
import 'section_header.dart';

/// ─────────────────────────────────────────────────────────────
///  «الأقسام» — شبكة ٢×٢ بالتصميم المعتمد:
///  المبيعات و CRM / المخزون / الموظفين والحضور / التقارير
///  كل بطاقة بسطر حالة حي من ملخص اللوحة،
///  والبطاقات مصفّاة بصلاحيات المستخدم.
/// ─────────────────────────────────────────────────────────────
class ModulesSection extends StatelessWidget {
  const ModulesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final perms = PermissionService();
    final summary = context.watch<HomeProvider>().summary;

    final cards = <_SectionCardData>[
      if (perms.canView(FormNames.managerSales) ||
          perms.canView(FormNames.partiesList) ||
          perms.canView(FormNames.quotationsList))
        _SectionCardData(
          title: 'المبيعات و CRM',
          status: _salesStatus(summary),
          icon: Icons.groups_2_outlined,
          formName: FormNames.managerSales,
        ),
      if (perms.canView(FormNames.stockLevels) ||
          perms.canView(FormNames.productsList))
        _SectionCardData(
          title: 'المخزون',
          status: _stockStatus(summary),
          icon: Icons.inventory_2_outlined,
          formName: FormNames.stockLevels,
        ),
      if (perms.canView(FormNames.employeesList) ||
          perms.canView(FormNames.empAttendance))
        _SectionCardData(
          title: 'الموظفين والحضور',
          status: _hrStatus(summary),
          icon: Icons.badge_outlined,
          formName: FormNames.employeesList,
        ),
      if (perms.isAdmin ||
          perms.isAccountManager ||
          perms.canView('frmIncomeStatement') ||
          perms.canView('frm_CashFlowNew') ||
          perms.canView('rpt_IncomeStatement') ||
          perms.canView(FormNames.cashBoxDashboard))
        _SectionCardData(
          title: 'التقارير',
          status: _reportsStatus(summary),
          icon: Icons.assessment_outlined,
          formName: FormNames.financialReports,
        ),
    ];

    if (cards.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'الأقسام',
          // «عرض الكل» تفتح الدرج حيث تقع كل الأقسام (لا توجد شاشة
          // وسيطة لكل الأقسام، والدرج هو وجهة «المزيد» المعتمدة)
          trailing: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () => Scaffold.of(context).openDrawer(),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                'عرض الكل',
                style: TextStyle(
                  color: AppColors.goldDark,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          itemCount: cards.length,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.35,
          ),
          itemBuilder: (context, index) => _SectionCard(
            data: cards[index],
            onTap: () => _openSection(context, cards[index].formName),
          ),
        ),
      ],
    );
  }

  static String _salesStatus(Map<String, dynamic> summary) {
    final open = summary['openInvoices'];
    final quotes = summary['quotationsToday'];
    if (open != null || quotes != null) {
      final parts = <String>[
        if (open != null) '$open فاتورة مفتوحة',
        if (quotes != null) '$quotes عروض أسعار اليوم',
      ];
      return parts.join('، ');
    }
    // مفاتيح /api/dashboard الفعلية مع احتياطي للقِدم
    final leads = summary['newClientsToday'] ?? summary['leads'];
    final opps = summary['openOpportunities'] ?? summary['opportunities'];
    final parts = <String>[
      if (leads != null && leads != 0) '$leads عميل محتمل',
      if (opps != null && opps != 0) '$opps فرصة مفتوحة',
    ];
    return parts.isEmpty ? 'متابعة المبيعات اليومية' : parts.join('، ');
  }

  static String _stockStatus(Map<String, dynamic> summary) {
    final low = summary['lowStock'];
    if (low is num && low > 0) return '$low أصناف منخفضة';
    return 'لا أصناف منخفضة';
  }

  static String _hrStatus(Map<String, dynamic> summary) {
    final present = summary['presentToday'];
    final total = summary['employees'];
    if (present != null && total != null) return '$present حاضر من $total اليوم';
    if (total != null) return '$total موظف';
    return 'متابعة الحضور اليومي';
  }

  static String _reportsStatus(Map<String, dynamic> summary) {
    final ready = summary['latestReadyReport'];
    if (ready != null && '$ready'.isNotEmpty) return '$ready';
    return 'التقارير المالية والمحاسبية';
  }

  void _openSection(BuildContext context, String formName) {
    final auth = AuthProvider();
    final userId = auth.userId;
    final username = auth.username ?? '';
    if (userId == null) return;

    final Widget screen = switch (formName) {
      FormNames.managerSales => CrmDashboardScreen(
        userId: userId,
        username: username,
      ),
      FormNames.stockLevels => StockLevelsScreen(
        userId: userId,
        username: username,
      ),
      FormNames.employeesList => EmployeesScreen(
        userId: userId,
        username: username,
      ),
      _ => FinancialReportsScreen(
        userId: userId,
        username: username,
      ),
    };

    navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => screen));
  }
}

class _SectionCardData {
  final String title;
  final String status;
  final IconData icon;
  final String formName;

  const _SectionCardData({
    required this.title,
    required this.status,
    required this.icon,
    required this.formName,
  });
}

class _SectionCard extends StatelessWidget {
  final _SectionCardData data;
  final VoidCallback onTap;

  const _SectionCard({required this.data, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: AppColors.classicCard(isDark),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                data.icon,
                size: 22,
                color: AppColors.classicText(isDark),
              ),
              const Spacer(),
              Text(
                data.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                data.status,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.classicText2(isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
