import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../models/dashboard_model.dart';
import '../../../services/app_colors.dart';
import '../../../services/design_tokens.dart';
import 'crm_section_header.dart';

/// لوحة الشرف كما في الصورة المعتمدة: ترتيب واضح، أول كارت
/// كحلي ممتلئ بميدالية ذهبية، وباقي الموظفين كروت عاجية/
/// داكنة بميداليات أيقونية للمركزين الثاني والثالث ورقم
/// ترتيب لما بعدهما. كل أرقام الموظف في شبكة موسومة،
/// والخلية الصفرية/الفارغة مخفية. الخط يتبع الإعدادات.
class CrmLeaderboard extends StatelessWidget {
  final List<LeaderboardItem> leaderboard;
  final bool isDark;

  const CrmLeaderboard({
    super.key,
    required this.leaderboard,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    if (leaderboard.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.classicBorder(isDark)),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: isDark ? 0.25 : 0.06),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CrmSectionHeader(
              title: 'لوحة الشرف',
              icon: Icons.emoji_events_rounded,
              iconColor: AppColors.gold,
              subtitle: 'أداء فريق المبيعات (${leaderboard.length} موظف)',
              isDark: isDark,
            ),
            ...leaderboard.asMap().entries.map((entry) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: entry.key < leaderboard.length - 1
                      ? AppSpacing.md
                      : 0,
                ),
                child: _buildEmployeeCard(entry.value, entry.key),
              );
            }),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 500.ms, delay: 550.ms);
  }

  // ======================================
  // كارت موظف واحد
  // ======================================
  Widget _buildEmployeeCard(LeaderboardItem item, int index) {
    final rank = index + 1;
    final isFirst = rank == 1;
    final conversionPercent = (item.conversionRate / 100).clamp(0.0, 1.0);

    // ألوان السطح: الأول كحلي دائمًا، والباقي سطح داخلي
    final nameColor = isFirst
        ? const Color(0xFFF7F1E5)
        : AppColors.classicText(isDark);
    final mutedColor = isFirst
        ? const Color(0xFFF7F1E5).withValues(alpha: 0.78)
        : AppColors.classicText2(isDark);
    final moneyColor = isFirst
        ? AppColors.goldLight
        : AppColors.classicGold(isDark);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        gradient: isFirst
            ? const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  AppColors.navyLight,
                  AppColors.navy,
                  AppColors.navyDark,
                ],
              )
            : null,
        color: isFirst ? null : AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isFirst
              ? AppColors.gold.withValues(alpha: 0.60)
              : AppColors.classicBorder(isDark),
          width: isFirst ? 1.4 : 1,
        ),
        boxShadow: isFirst
            ? [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // -- الترويسة: ميدالية/ترتيب + أفاتار + اسم،
          // والمبلغ وشارة التحويل تحت الاسم حتى لا يُخنق
          // الاسم عند عرض 360 أو خط كبير --
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildRankBadge(rank, isFirst),
              const SizedBox(width: 10),
              _buildAvatar(item, isFirst),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.fullName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: nameColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'المركز $rank',
                      maxLines: 1,
                      style: TextStyle(
                        color: mutedColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          _money(item.actualRevenue),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: moneyColor,
                            fontSize: isFirst ? 19 : 16,
                            fontWeight: FontWeight.w900,
                            height: 1.2,
                          ),
                        ),
                        _buildConversionChip(item, isFirst),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          // -- شريط نسبة التحويل --
          const SizedBox(height: AppSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              children: [
                Container(
                  height: 6,
                  color: isFirst
                      ? Colors.white.withValues(alpha: 0.18)
                      : AppColors.classicBorder(isDark),
                ),
                FractionallySizedBox(
                  widthFactor: conversionPercent,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isFirst
                            ? const [AppColors.goldLight, AppColors.gold]
                            : [AppColors.classicGold(isDark), AppColors.gold],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // -- شبكة كل الأرقام موسومة --
          const SizedBox(height: AppSpacing.md),
          _buildStatsGrid(item, isFirst, mutedColor, nameColor),
        ],
      ),
    ).animate().fadeIn(
      delay: Duration(milliseconds: 80 * index),
      duration: 400.ms,
    );
  }

  /// ميدالية أيقونية للثلاثة الأوائل، ورقم ترتيب لما بعدهم.
  Widget _buildRankBadge(int rank, bool isFirst) {
    final (IconData? icon, Color color) = switch (rank) {
      1 => (Icons.emoji_events_rounded, AppColors.gold),
      2 => (Icons.workspace_premium_rounded, AppColors.medalSilver),
      3 => (Icons.military_tech_rounded, AppColors.medalBronze),
      _ => (null, AppColors.classicText2(isDark)),
    };
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: isFirst
            ? AppColors.gold
            : color.withValues(alpha: isDark ? 0.20 : 0.16),
        shape: BoxShape.circle,
        border: Border.all(
          color: isFirst ? AppColors.goldLight : color.withValues(alpha: 0.55),
          width: 1.4,
        ),
      ),
      child: Center(
        child: icon != null
            ? Icon(icon, size: 22, color: isFirst ? AppColors.navy : color)
            : Text(
                '$rank',
                maxLines: 1,
                style: TextStyle(
                  color: AppColors.classicText(isDark),
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }

  Widget _buildAvatar(LeaderboardItem item, bool isFirst) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: isFirst ? Colors.white.withValues(alpha: 0.12) : AppColors.navy,
        shape: BoxShape.circle,
        border: Border.all(
          color: isFirst
              ? AppColors.gold.withValues(alpha: 0.75)
              : AppColors.gold.withValues(alpha: 0.45),
          width: 1.4,
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _getInitials(item.fullName),
              maxLines: 1,
              style: TextStyle(
                color: isFirst ? AppColors.goldLight : const Color(0xFFF7F1E5),
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConversionChip(LeaderboardItem item, bool isFirst) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: isFirst
            ? AppColors.gold
            : AppColors.classicGold(isDark).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: isFirst
            ? null
            : Border.all(
                color: AppColors.classicGold(isDark).withValues(alpha: 0.40),
              ),
      ),
      child: Text(
        'التحويل ${_percent(item.conversionRate)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isFirst ? AppColors.navy : AppColors.classicGold(isDark),
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  // ======================================
  // شبكة الأرقام الموسومة
  // ======================================
  Widget _buildStatsGrid(
    LeaderboardItem item,
    bool isFirst,
    Color mutedColor,
    Color valueColor,
  ) {
    final cells = <_StatCell>[
      if (item.employeeId != 0)
        _StatCell(Icons.badge_rounded, 'كود الموظف', '${item.employeeId}'),
      if (item.totalOpportunities != 0)
        _StatCell(
          Icons.groups_rounded,
          'إجمالي الفرص',
          '${item.totalOpportunities}',
        ),
      if (item.wonDeals != 0)
        _StatCell(
          Icons.check_circle_rounded,
          'صفقات رابحة',
          '${item.wonDeals}',
        ),
      if (item.lostDeals != 0)
        _StatCell(Icons.cancel_rounded, 'صفقات خاسرة', '${item.lostDeals}'),
      if (item.expectedRevenue != 0)
        _StatCell(
          Icons.account_balance_wallet_rounded,
          'الإيراد المتوقع',
          _money(item.expectedRevenue),
        ),
      if (item.actualRevenue != 0)
        _StatCell(
          Icons.payments_rounded,
          'الإيراد الفعلي',
          _money(item.actualRevenue),
        ),
      if (item.conversionRate != 0)
        _StatCell(
          Icons.trending_up_rounded,
          'نسبة التحويل',
          _percent(item.conversionRate),
        ),
      if (item.avgCloseTime != 0)
        _StatCell(
          Icons.timer_rounded,
          'متوسط وقت الإغلاق',
          '${item.avgCloseTime}د',
        ),
      if (item.totalInteractions != 0)
        _StatCell(
          Icons.chat_bubble_outline_rounded,
          'إجمالي التفاعلات',
          '${item.totalInteractions}',
        ),
      if (item.dailyActivityRate != 0)
        _StatCell(
          Icons.bolt_rounded,
          'معدل النشاط اليومي',
          '${_trimNumber(item.dailyActivityRate)}/ي',
        ),
      if (item.completedTasks != 0)
        _StatCell(
          Icons.assignment_turned_in_rounded,
          'مهام مكتملة',
          '${item.completedTasks}',
        ),
      if (item.overdueTasks != 0)
        _StatCell(
          Icons.warning_amber_rounded,
          'مهام متأخرة',
          '${item.overdueTasks}',
          alert: true,
        ),
    ];

    if (cells.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        // عند خط كبير (1.6) أو عرض ضيّق: عمود واحد آمن من الفيضان
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = (constraints.maxWidth >= 280 && scale < 1.45) ? 2 : 1;
        final cellWidth =
            (constraints.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: cells.map((cell) {
            final accent = cell.alert
                ? AppColors.classicError(isDark)
                : (isFirst
                      ? AppColors.goldLight
                      : AppColors.classicGold(isDark));
            return SizedBox(
              width: cellWidth,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isFirst
                      ? Colors.white.withValues(alpha: 0.08)
                      : AppColors.classicCard(isDark),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: isFirst
                        ? AppColors.gold.withValues(alpha: 0.30)
                        : AppColors.classicBorder(isDark),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(cell.icon, size: 15, color: accent),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            cell.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: mutedColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      cell.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: cell.alert ? accent : valueColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  // === Helpers ===
  String _getInitials(String fullName) {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty);
    final list = parts.toList();
    if (list.length >= 2) return '${list[0][0]}${list[1][0]}';
    return list.isNotEmpty ? list[0][0] : '؟';
  }

  /// مبلغ بفواصل آلاف + «ج.م» دون اختصار يخفي الرقم الحقيقي.
  String _money(double amount) => '${_grouped(amount)} ج.م';

  String _grouped(double amount) {
    final negative = amount < 0;
    final abs = amount.abs();
    final fixed = abs.toStringAsFixed(2);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final buffer = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) buffer.write(',');
      buffer.write(intPart[i]);
    }
    var fraction = parts.length > 1 ? parts[1] : '';
    fraction = fraction.replaceAll(RegExp(r'0+$'), '');
    final result = fraction.isEmpty ? buffer.toString() : '$buffer.$fraction';
    return negative ? '-$result' : result;
  }

  String _percent(double value) => '${_trimNumber(value)}%';

  String _trimNumber(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(1);
  }
}

class _StatCell {
  final IconData icon;
  final String label;
  final String value;
  final bool alert;

  const _StatCell(this.icon, this.label, this.value, {this.alert = false});
}
