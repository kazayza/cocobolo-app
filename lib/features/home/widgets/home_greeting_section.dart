import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../services/app_colors.dart';
import '../providers/home_provider.dart';

/// الترحيب والتاريخ انتقلا إلى الهيدر بجوار اللوجو (ملاحظة المالك:
/// صورة المستخدم كانت مكررة مرتين). يتبقى هنا فقط سطر «لا مستحقات»
/// عند غياب أي مستحق — حينها هو معلومة جديدة لا تكرار.
class HomeGreetingSection extends StatelessWidget {
  const HomeGreetingSection({super.key, this.now});

  /// وقت ثابت اختياري (للقطات الذهبية).
  final DateTime? now;

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('${v ?? ''}') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final summary = context.watch<HomeProvider>().summary;
    final hasDues = _asInt(summary['followUpsOverdue']) > 0 ||
        _asInt(summary['tasksToday']) > 0 ||
        _asInt(summary['pendingApprovals']) > 0;
    if (hasDues) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Text(
        'لا مستحقات معلقة اليوم — يومك هادئ',
        style: TextStyle(
          fontSize: 12.5,
          height: 1.5,
          color: AppColors.classicText2(isDark),
        ),
      ),
    );
  }
}
