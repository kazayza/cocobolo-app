import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../providers/auth_provider.dart';
import '../../../../services/app_colors.dart';
import '../providers/home_provider.dart';

/// سطر التاريخ + التحية باسم المستخدم + ملخص يُبنى من البيانات الفعلية
/// (المتابعات المتأخرة + التكليفات الجديدة + طلبات الاعتماد المعلقة).
class HomeGreetingSection extends StatelessWidget {
  const HomeGreetingSection({super.key, this.now});

  /// وقت ثابت اختياري (للقطات الذهبية حتى لا تتغير مع الساعة/اليوم).
  final DateTime? now;

  static const List<String> _weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  String _greeting(DateTime now) {
    final hour = now.hour;
    if (hour >= 5 && hour < 12) return 'صباح الخير';
    if (hour >= 12 && hour < 17) return 'مساء النور';
    return 'مساء الخير';
  }

  String _firstName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty ? fullName : parts.first;
  }

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('${v ?? ''}') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = AuthProvider();
    final displayName =
        (auth.fullName != null && auth.fullName!.trim().isNotEmpty)
            ? auth.fullName!
            : (auth.username ?? '');

    final now = this.now ?? DateTime.now();
    final dateText =
        '${_weekdays[now.weekday - 1]} ${DateFormat('d MMMM y', 'ar').format(now)}';

    final summary = context.watch<HomeProvider>().summary;
    final overdue = _asInt(summary['followUpsOverdue']);
    final newTasks = _asInt(summary['tasksToday']);
    final approvals = _asInt(summary['pendingApprovals']);

    final parts = <String>[
      if (overdue > 0) '$overdue متابعات متأخرة',
      if (newTasks > 0) '$newTasks تكليفات جديدة',
      if (approvals > 0) '$approvals طلبات اعتماد بالانتظار',
    ];
    // لا سطر أرقام في التحية: الأعداد نفسها تظهر في بطاقة «أهم مهمة
    // اليوم» وقائمة المستحقات تحتها مباشرة، وتكرارها هنا كان أول مصادر
    // ثقل الشاشة. يظهر السطر فقط عند غياب أي مستحق — حينها هو معلومة
    // جديدة لا تكرار.
    final summaryLine =
        parts.isEmpty ? 'لا مستحقات معلقة اليوم — يومك هادئ' : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // سطر التاريخ بعلامتين ذهبيتين
          Row(
            children: [
              Icon(Icons.diamond, size: 7, color: AppColors.classicGold(isDark)),
              const SizedBox(width: 6),
              Text(
                dateText,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.classicText2(isDark),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.diamond, size: 7, color: AppColors.classicGold(isDark)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${_greeting(now)} يا ${_firstName(displayName)}',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.classicText(isDark),
            ),
          ),
          if (summaryLine != null) ...[
            const SizedBox(height: 4),
            Text(
              summaryLine,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: AppColors.classicText2(isDark),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
