import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../../services/app_colors.dart';
import '../../../services/design_tokens.dart';
import '../../../widgets/design_kit.dart';
import '../../../models/dashboard_model.dart';
import 'crm_section_header.dart';

/// تحليل التفاعلات — هوية كحلي #102139 / عاجي #F7F1E5 / ذهبي محدود
/// #C8A95E (AppColors.classic*). كل الأرقام ظاهرة: إجمالي/فرص
/// فريدة/متوسط لكل فرصة/تحولات، ثم حسب الحالة وحسب المصدر بأشرطة
/// كحلي وذهبي وأيقونة منصة موحدة بجانب شريطها لا بجانب الاسم.
/// الخط من إعدادات المستخدم.
class CrmInteractions extends StatelessWidget {
  final InteractionsData interactions;
  final bool isDark;

  const CrmInteractions({
    super.key,
    required this.interactions,
    required this.isDark,
  });

  bool get _dark => isDark;

  @override
  Widget build(BuildContext context) {
    final summary = interactions.summary;
    if (summary.totalInteractions == 0) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        radius: AppRadius.lg,
        child: Column(
          children: [
            CrmSectionHeader(
              title: 'تحليل التفاعلات',
              icon: Icons.forum_rounded,
              iconColor: AppColors.classicGold(_dark),
              subtitle: '${_group(summary.totalInteractions)} تفاعل',
              isDark: _dark,
            ),
            _mainStats(summary),
            if (interactions.byStatus.isNotEmpty) ...[
              const SizedBox(height: 12),
              _byStatusSection(),
            ],
            if (interactions.bySource.isNotEmpty) ...[
              const SizedBox(height: 12),
              _bySourceSection(),
            ],
          ],
        ),
      ),
    ).animate().fadeIn(duration: 500.ms, delay: 500.ms);
  }

  // === لوحة كحلية: الإحصائيات الرئيسية الأربع ===
  Widget _mainStats(InteractionsSummary summary) {
    final stats = <_Stat>[
      _Stat(Icons.forum_rounded, 'إجمالي', _group(summary.totalInteractions)),
      _Stat(
        Icons.track_changes_rounded,
        'فرص فريدة',
        _group(summary.uniqueOpportunities),
      ),
      _Stat(
        Icons.analytics_rounded,
        'متوسط/فرصة',
        summary.avgPerOpportunity.toStringAsFixed(1),
      ),
      _Stat(Icons.swap_horiz_rounded, 'تحولات', _group(summary.stageChanges)),
    ];
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: _dark
              ? [AppColors.classicDarkInner, AppColors.classicDarkBg]
              : [AppColors.navyLight, AppColors.navy],
        ),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: _dark ? 0.45 : 0.35),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cellWidth = (constraints.maxWidth - 14) / 2;
          return Wrap(
            spacing: 14,
            runSpacing: 16,
            children: stats
                .map(
                  (stat) => SizedBox(width: cellWidth, child: _heroStat(stat)),
                )
                .toList(),
          );
        },
      ),
    );
  }

  Widget _heroStat(_Stat stat) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(stat.icon, size: 19, color: AppColors.classicGoldChampagne),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  stat.value,
                  maxLines: 1,
                  style: const TextStyle(
                    color: AppColors.classicLightBg,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
              ),
              Text(
                stat.label,
                style: TextStyle(
                  color: AppColors.classicLightBg.withValues(alpha: 0.78),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // === حسب الحالة ===
  Widget _byStatusSection() {
    final byStatus = interactions.byStatus;
    final total = byStatus.fold<int>(0, (sum, item) => sum + item.count);
    final maxCount = byStatus.fold<int>(
      0,
      (m, item) => item.count > m ? item.count : m,
    );

    return _panel(
      title: 'حسب الحالة',
      icon: Icons.assignment_rounded,
      child: Column(
        children: byStatus.asMap().entries.map((entry) {
          final item = entry.value;
          final isMax = maxCount > 0 && item.count == maxCount;
          return Padding(
            padding: EdgeInsets.only(
              bottom: entry.key == byStatus.length - 1 ? 0 : 12,
            ),
            child: _countRow(
              name: item.name,
              count: item.count,
              factor: total > 0 ? item.count / total : 0.0,
              goldBar: isMax,
            ),
          );
        }).toList(),
      ),
    );
  }

  // === حسب المصدر ===
  Widget _bySourceSection() {
    final bySource = interactions.bySource;
    final total = bySource.fold<int>(0, (sum, item) => sum + item.count);
    final maxCount = bySource.fold<int>(
      0,
      (m, item) => item.count > m ? item.count : m,
    );

    return _panel(
      title: 'حسب المصدر',
      icon: Icons.campaign_rounded,
      child: Column(
        children: bySource.asMap().entries.map((entry) {
          final item = entry.value;
          final isMax = maxCount > 0 && item.count == maxCount;
          return Padding(
            padding: EdgeInsets.only(
              bottom: entry.key == bySource.length - 1 ? 0 : 12,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: _countRow(
                    name: item.name,
                    count: item.count,
                    factor: total > 0 ? item.count / total : 0.0,
                    goldBar: isMax,
                  ),
                ),
                const SizedBox(width: 12),
                _brandTile('${item.icon ?? ''} ${item.name}'),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _countRow({
    required String name,
    required int count,
    required double factor,
    required bool goldBar,
  }) {
    final barColor = goldBar
        ? AppColors.classicGold(_dark)
        : (_dark ? AppColors.classicInfo(true) : AppColors.navy);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  color: AppColors.classicText(_dark),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              _group(count),
              style: TextStyle(
                color: barColor,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Stack(
            children: [
              Container(height: 8, color: AppColors.classicInner(_dark)),
              FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: factor == 0 ? 0.0 : factor.clamp(0.03, 1.0),
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: goldBar
                          ? AppColors.classicGoldGradient(_dark)
                          : (_dark
                                ? [
                                    AppColors.classicInfo(true),
                                    AppColors.classicGoldChampagne,
                                  ]
                                : [AppColors.navy, AppColors.navyLight]),
                    ),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _panel({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_dark)
            .withValues(alpha: _dark ? 0.5 : 0.6),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(_dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.classicGold(_dark)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: AppColors.classicText(_dark),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  // === أيقونة منصة موحدة (تطبيع FB / IG / WA وغيرها) ===
  Widget _brandTile(String rawName) {
    final brand = _brandFor(rawName);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _dark ? AppColors.classicDarkCard : AppColors.classicLightCard,
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(_dark)),
      ),
      child: brand.fa != null
          ? FaIcon(brand.fa, color: brand.color, size: 19)
          : Icon(brand.icon, color: brand.color, size: 19),
    );
  }

  _Brand _brandFor(String rawName) {
    final lower = rawName.toLowerCase();
    final tokens = lower
        .split(RegExp(r'[^a-z]+'))
        .where((t) => t.isNotEmpty)
        .toSet();
    bool has(String needle) => lower.contains(needle);

    if (has('فيس') || has('face') || has('ميتا') || tokens.contains('fb')) {
      return const _Brand.fa(FontAwesomeIcons.facebook, AppBrand.facebook);
    }
    if (has('انست') || has('إنست') || has('insta') || tokens.contains('ig')) {
      return const _Brand.fa(FontAwesomeIcons.instagram, AppBrand.instagram);
    }
    if (has('واتس') || has('whats') || tokens.contains('wa')) {
      return const _Brand.fa(FontAwesomeIcons.whatsapp, AppColors.whatsapp);
    }
    if (has('تيك') || has('tik')) {
      return _Brand.fa(
        FontAwesomeIcons.tiktok,
        _dark ? AppColors.classicText(true) : AppColors.navy,
      );
    }
    if (has('جوجل') || has('google')) {
      return const _Brand.fa(FontAwesomeIcons.google, AppBrand.google);
    }
    if (has('يوتيوب') || has('youtube')) {
      return const _Brand.fa(FontAwesomeIcons.youtube, AppBrand.youtube);
    }
    if (has('لينكد') || has('linked')) {
      return const _Brand.fa(FontAwesomeIcons.linkedin, AppBrand.linkedin);
    }
    if (has('تويتر') || has('twitter') || tokens.contains('x')) {
      return _Brand.fa(
        FontAwesomeIcons.xTwitter,
        _dark ? AppColors.classicText(true) : AppColors.navy,
      );
    }
    if (has('سناب') || has('snap')) {
      return _Brand.fa(FontAwesomeIcons.snapchat, AppColors.classicGold(_dark));
    }
    if (has('تليجرام') || has('telegram')) {
      return _Brand.fa(FontAwesomeIcons.telegram, AppColors.classicInfo(_dark));
    }
    if (has('تليفون') || has('هاتف') || has('مكالمة') || has('phone')) {
      return _Brand.fa(FontAwesomeIcons.phone, AppColors.classicSuccess(_dark));
    }
    if (has('موقع') || has('website') || tokens.contains('web')) {
      return _Brand.fa(FontAwesomeIcons.globe, AppColors.classicInfo(_dark));
    }
    if (has('زيارة') || has('visit') || has('فرع') || has('معرض')) {
      return _Brand.fa(FontAwesomeIcons.store, AppColors.classicGold(_dark));
    }
    if (has('إحالة') || has('احالة') || has('refer') || has('ترشيح')) {
      return _Brand.fa(
        FontAwesomeIcons.handshake,
        AppColors.classicGold(_dark),
      );
    }
    return _Brand.fa(FontAwesomeIcons.bullhorn, AppColors.classicGold(_dark));
  }

  String _group(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return '${negative ? '-' : ''}$buffer';
  }
}

class _Stat {
  final IconData icon;
  final String label;
  final String value;

  const _Stat(this.icon, this.label, this.value);
}

class _Brand {
  final FaIconData? fa;
  final IconData? icon;
  final Color color;

  const _Brand.fa(this.fa, this.color) : icon = null;
}
