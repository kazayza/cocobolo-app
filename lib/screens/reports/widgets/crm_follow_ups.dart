import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../models/dashboard_model.dart';
import '../../../services/app_colors.dart';
import '../../../services/app_haptics.dart';
import '../../../services/design_tokens.dart';
import 'crm_section_header.dart';

/// المتابعات القادمة والفرص الراكدة كما في الصورة المعتمدة:
/// كروت منظمة بكل البيانات في شبكة موسومة (الفارغ مخفي)،
/// هواتف LTR، تواريخ عربية في سطر واحد، وزرارا اتصال
/// كحلي وواتساب بأيقونتي FontAwesome الأصليتين وبنفس
/// منطق فتح الروابط الحالي حرفيًا. الخط يتبع الإعدادات.
class CrmFollowUps extends StatelessWidget {
  final List<FollowUpItem> followUps;
  final List<StagnantItem> stagnant;
  final bool isDark;

  const CrmFollowUps({
    super.key,
    required this.followUps,
    required this.stagnant,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    if (followUps.isEmpty && stagnant.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        if (followUps.isNotEmpty) _buildFollowUpsSection(),
        if (stagnant.isNotEmpty) _buildStagnantSection(),
      ],
    );
  }

  // ======================================
  // المتابعات القادمة
  // ======================================
  Widget _buildFollowUpsSection() {
    final sortedFollowUps = List<FollowUpItem>.from(followUps)
      ..sort((a, b) {
        final order = {'overdue': 0, 'today': 1, 'tomorrow': 2, 'upcoming': 3};
        return (order[a.followUpStatus] ?? 4).compareTo(
          order[b.followUpStatus] ?? 4,
        );
      });

    final overdueCount = sortedFollowUps
        .where((f) => f.followUpStatus == 'overdue')
        .length;
    final todayCount = sortedFollowUps
        .where((f) => f.followUpStatus == 'today')
        .length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: _sectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CrmSectionHeader(
              title: 'المتابعات القادمة',
              icon: Icons.notifications_active_rounded,
              iconColor: AppColors.warning,
              subtitle:
                  '${followUps.length} متابعة'
                  '${overdueCount > 0 ? ' • $overdueCount متأخرة' : ''}'
                  '${todayCount > 0 ? ' • $todayCount اليوم' : ''}',
              isDark: isDark,
            ),
            ...sortedFollowUps.asMap().entries.map((entry) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: entry.key < sortedFollowUps.length - 1
                      ? AppSpacing.md
                      : 0,
                ),
                child: _buildFollowUpItem(entry.value, entry.key),
              );
            }),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 500.ms, delay: 650.ms);
  }

  Widget _buildFollowUpItem(FollowUpItem item, int index) {
    final statusConfig = _getFollowUpStatusConfig(item.followUpStatus);

    return _itemCard(
      accent: statusConfig.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _iconTile(statusConfig.icon, statusConfig.color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.clientName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.classicText(isDark),
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _chip(statusConfig.label, statusConfig.color),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _infoGrid([
            if (item.opportunityId != 0)
              _InfoCell(
                Icons.badge_rounded,
                'رقم الفرصة',
                '${item.opportunityId}',
              ),
            if (item.stageName.isNotEmpty)
              _InfoCell(
                Icons.stairs_rounded,
                'المرحلة',
                item.stageName,
                dotColor: _parseStageColor(item.stageColor),
              ),
            if (item.employeeName != null && item.employeeName!.isNotEmpty)
              _InfoCell(Icons.person_rounded, 'الموظف', item.employeeName!),
            if (item.nextFollowUpDate.isNotEmpty)
              _InfoCell(
                Icons.calendar_month_rounded,
                'تاريخ المتابعة',
                _formatDate(item.nextFollowUpDate),
                oneLine: true,
              ),
            _InfoCell(
              Icons.schedule_rounded,
              'الموعد',
              _getDaysText(item.daysUntil),
            ),
            if (item.phone != null && item.phone!.isNotEmpty)
              _InfoCell(Icons.phone_rounded, 'الهاتف', item.phone!, ltr: true),
          ]),
          if (item.notes != null && item.notes!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _noteRow(Icons.sticky_note_2_rounded, item.notes!),
          ],
          if (item.phone != null && item.phone!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            _buildActionButtons(item.phone!),
          ],
        ],
      ),
    ).animate().fadeIn(
      delay: Duration(milliseconds: 80 * index),
      duration: 400.ms,
    );
  }

  // ======================================
  // الفرص الراكدة
  // ======================================
  Widget _buildStagnantSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: _sectionCard(
        borderColor: AppColors.classicWarning(isDark).withValues(alpha: 0.45),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CrmSectionHeader(
              title: 'فرص راكدة',
              icon: Icons.hourglass_empty_rounded,
              iconColor: AppColors.warning,
              subtitle: '${stagnant.length} فرصة بدون تفاعل +7 أيام',
              isDark: isDark,
            ),
            ...stagnant.asMap().entries.map((entry) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: entry.key < stagnant.length - 1 ? AppSpacing.md : 0,
                ),
                child: _buildStagnantItem(entry.value, entry.key),
              );
            }),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 500.ms, delay: 700.ms);
  }

  Widget _buildStagnantItem(StagnantItem item, int index) {
    final urgencyColor = _getUrgencyColor(item.daysSinceContact);

    return _itemCard(
      accent: urgencyColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // مؤشر أيام الركود
              Container(
                width: 48,
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: urgencyColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: urgencyColor.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${item.daysSinceContact}',
                      maxLines: 1,
                      style: TextStyle(
                        color: urgencyColor,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      'يوم',
                      maxLines: 1,
                      style: TextStyle(
                        color: urgencyColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.clientName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.classicText(isDark),
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
              ),
              if (item.expectedValue != null && item.expectedValue! > 0) ...[
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.classicGold(isDark)
                          .withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: AppColors.classicGold(isDark)
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      _money(item.expectedValue!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.classicGold(isDark),
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _infoGrid([
            if (item.opportunityId != 0)
              _InfoCell(
                Icons.badge_rounded,
                'رقم الفرصة',
                '${item.opportunityId}',
              ),
            if (item.stageName.isNotEmpty)
              _InfoCell(
                Icons.stairs_rounded,
                'المرحلة',
                item.stageName,
                dotColor: _parseStageColor(item.stageColor),
              ),
            if (item.employeeName != null && item.employeeName!.isNotEmpty)
              _InfoCell(Icons.person_rounded, 'الموظف', item.employeeName!),
            _InfoCell(
              Icons.hourglass_empty_rounded,
              'أيام بدون تفاعل',
              '${item.daysSinceContact} يوم',
            ),
            if (item.expectedValue != null && item.expectedValue! > 0)
              _InfoCell(
                Icons.payments_rounded,
                'القيمة المتوقعة',
                _money(item.expectedValue!),
              ),
            if (item.lastContactDate != null &&
                item.lastContactDate!.isNotEmpty)
              _InfoCell(
                Icons.history_rounded,
                'آخر تواصل',
                _formatDate(item.lastContactDate!),
                oneLine: true,
              ),
            if (item.lastUpdatedAt != null && item.lastUpdatedAt!.isNotEmpty)
              _InfoCell(
                Icons.update_rounded,
                'آخر تحديث',
                _formatDate(item.lastUpdatedAt!),
                oneLine: true,
              ),
            if (item.phone != null && item.phone!.isNotEmpty)
              _InfoCell(Icons.phone_rounded, 'الهاتف', item.phone!, ltr: true),
          ]),
          if (item.lastInteractionSummary != null &&
              item.lastInteractionSummary!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _noteRow(
              Icons.chat_bubble_outline_rounded,
              item.lastInteractionSummary!,
            ),
          ],
          if (item.notes != null && item.notes!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _noteRow(Icons.sticky_note_2_rounded, item.notes!),
          ],
          if (item.phone != null && item.phone!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            _buildActionButtons(item.phone!),
          ],
        ],
      ),
    ).animate().fadeIn(
      delay: Duration(milliseconds: 80 * index),
      duration: 400.ms,
    );
  }

  // ======================================
  // أزرار الاتصال والواتساب (كما في الصورة)
  // ======================================
  Widget _buildActionButtons(String phone) {
    return Row(
      children: [
        // اتصال — كحلي ممتلئ بأيقونة FontAwesome الأصلية
        Expanded(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                AppHaptics.tap();
                _makeCall(phone);
              },
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.navyLight, AppColors.navy],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FaIcon(
                      FontAwesomeIcons.phone,
                      color: Color(0xFFF7F1E5),
                      size: 16,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        'اتصال',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: const Color(0xFFF7F1E5),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        // واتساب — مفرّغ بأيقونة FontAwesome الأصلية
        Expanded(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                AppHaptics.tap();
                _openWhatsApp(phone);
              },
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.classicCard(isDark),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: AppColors.whatsapp.withValues(alpha: 0.65),
                    width: 1.3,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FaIcon(
                      FontAwesomeIcons.whatsapp,
                      color: AppColors.whatsapp,
                      size: 18,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        'واتساب',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.classicSuccess(isDark),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ======================================
  // مكوّنات مشتركة
  // ======================================
  Widget _sectionCard({required Widget child, Color? borderColor}) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: borderColor ?? AppColors.classicBorder(isDark),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: isDark ? 0.25 : 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _itemCard({required Color accent, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: accent.withValues(alpha: 0.38)),
      ),
      child: child,
    );
  }

  Widget _iconTile(IconData icon, Color color) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.40)),
      ),
      child: Icon(icon, color: color, size: 21),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.40)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  /// شبكة معلومات موسومة: عمودان، وعمود واحد عند خط كبير.
  Widget _infoGrid(List<_InfoCell> cells) {
    if (cells.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = (constraints.maxWidth >= 280 && scale < 1.45) ? 2 : 1;
        final cellWidth =
            (constraints.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: cells.map((cell) {
            final value = Text(
              cell.value,
              maxLines: cell.oneLine || cell.ltr ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.start,
              style: TextStyle(
                color: AppColors.classicText(isDark),
                fontSize: 13,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
            );
            return SizedBox(
              width: cellWidth,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.classicCard(isDark),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (cell.dotColor != null) ...[
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: cell.dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                        ] else ...[
                          Icon(
                            cell.icon,
                            size: 15,
                            color: AppColors.classicGold(isDark),
                          ),
                          const SizedBox(width: 5),
                        ],
                        Expanded(
                          child: Text(
                            cell.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.classicText2(isDark),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    if (cell.ltr)
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: value,
                        ),
                      )
                    else
                      value,
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _noteRow(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.classicGold(isDark)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.classicText2(isDark),
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ======================================
  // Helpers — منطق فتح الروابط كما هو حرفيًا
  // ======================================
  Future<void> _makeCall(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    String cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.startsWith('0')) {
      cleanPhone = '2$cleanPhone';
    }
    if (!cleanPhone.startsWith('2')) {
      cleanPhone = '2$cleanPhone';
    }

    final uri = Uri.parse('https://wa.me/$cleanPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  String _formatDate(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      const months = [
        'يناير',
        'فبراير',
        'مارس',
        'أبريل',
        'مايو',
        'يونيو',
        'يوليو',
        'أغسطس',
        'سبتمبر',
        'أكتوبر',
        'نوفمبر',
        'ديسمبر',
      ];
      return '${date.day} ${months[date.month - 1]}';
    } catch (e) {
      return dateStr;
    }
  }

  String _getDaysText(int days) {
    if (days < 0) return 'متأخر ${days.abs()} يوم';
    if (days == 0) return 'اليوم';
    if (days == 1) return 'غداً';
    return 'بعد $days أيام';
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

  _FollowUpStatusConfig _getFollowUpStatusConfig(String status) {
    switch (status) {
      case 'overdue':
        return _FollowUpStatusConfig(
          color: AppColors.classicError(isDark),
          icon: Icons.event_busy_rounded,
          label: 'متأخر',
        );
      case 'today':
        return _FollowUpStatusConfig(
          color: AppColors.classicWarning(isDark),
          icon: Icons.today_rounded,
          label: 'اليوم',
        );
      case 'tomorrow':
        return _FollowUpStatusConfig(
          color: AppColors.classicInfo(isDark),
          icon: Icons.event_rounded,
          label: 'غداً',
        );
      default:
        return _FollowUpStatusConfig(
          color: AppColors.classicSuccess(isDark),
          icon: Icons.schedule_rounded,
          label: 'قادم',
        );
    }
  }

  Color _getUrgencyColor(int days) {
    if (days >= 30) return AppColors.classicError(isDark);
    if (days >= 14) return AppColors.classicWarning(isDark);
    if (days >= 7) return AppColors.classicWarning(isDark);
    return AppColors.classicGold(isDark);
  }

  Color _parseStageColor(String? colorStr) {
    if (colorStr == null || colorStr.isEmpty) {
      return AppColors.classicInfo(isDark);
    }
    try {
      String hex = colorStr.replaceAll('#', '');
      if (hex.length == 6) hex = 'FF$hex';
      return Color(int.parse(hex, radix: 16));
    } catch (e) {
      return AppColors.classicInfo(isDark);
    }
  }
}

class _InfoCell {
  final IconData icon;
  final String label;
  final String value;
  final Color? dotColor;
  final bool ltr;
  final bool oneLine;

  const _InfoCell(
    this.icon,
    this.label,
    this.value, {
    this.dotColor,
    this.ltr = false,
    this.oneLine = false,
  });
}

class _FollowUpStatusConfig {
  final Color color;
  final IconData icon;
  final String label;

  _FollowUpStatusConfig({
    required this.color,
    required this.icon,
    required this.label,
  });
}
