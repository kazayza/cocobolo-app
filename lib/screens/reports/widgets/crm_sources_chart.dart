import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../../services/app_colors.dart';
import '../../../services/design_tokens.dart';
import '../../../widgets/design_kit.dart';
import '../../../models/dashboard_model.dart';
import 'crm_section_header.dart';

/// تحليل المصادر — هوية كحلي #102139 / عاجي #F7F1E5 / ذهبي محدود
/// #C8A95E (AppColors.classic*). صفوف بترتيبها كما هي، شريط تحويل
/// متناسب، وكل بيانات المصدر في شبكة موسومة (الفارغ مخفي)، وأيقونة
/// المنصة في بلاطتها بجانب شريط التحويل لا بجانب الاسم.
/// الخط من إعدادات المستخدم.
class CrmSourcesChart extends StatefulWidget {
  final List<SourceItem> sources;
  final bool isDark;

  const CrmSourcesChart({
    super.key,
    required this.sources,
    required this.isDark,
  });

  @override
  State<CrmSourcesChart> createState() => _CrmSourcesChartState();
}

class _CrmSourcesChartState extends State<CrmSourcesChart> {
  int? _selectedIndex;

  bool get _dark => widget.isDark;

  @override
  Widget build(BuildContext context) {
    if (widget.sources.isEmpty) return const SizedBox.shrink();

    final totalOpportunities = widget.sources.fold<int>(
      0,
      (sum, s) => sum + s.total,
    );
    final bestConversion = widget.sources.reduce(
      (a, b) => a.conversionRate > b.conversionRate ? a : b,
    );
    final highestRevenue = widget.sources.reduce(
      (a, b) => a.actualRevenue > b.actualRevenue ? a : b,
    );
    final fastestClose =
        widget.sources.where((s) => s.avgCloseTime > 0).toList()
          ..sort((a, b) => a.avgCloseTime.compareTo(b.avgCloseTime));
    final totalRevenue = widget.sources.fold<double>(
      0,
      (sum, s) => sum + s.actualRevenue,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        radius: AppRadius.lg,
        child: Column(
          children: [
            CrmSectionHeader(
              title: 'تحليل المصادر',
              icon: Icons.source_rounded,
              iconColor: AppColors.classicGold(_dark),
              subtitle:
                  '${_group(totalOpportunities)} فرصة من ${widget.sources.length} مصادر',
              isDark: _dark,
            ),
            ...widget.sources.asMap().entries.map(
              (entry) => _sourceRow(
                entry.value,
                entry.key,
                isBestConversion:
                    bestConversion.conversionRate > 0 &&
                    entry.value.sourceId == bestConversion.sourceId,
                isHighestRevenue:
                    highestRevenue.actualRevenue > 0 &&
                    entry.value.sourceId == highestRevenue.sourceId,
              ),
            ),
            const SizedBox(height: 4),
            _insights(bestConversion, fastestClose, totalRevenue),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 500.ms, delay: 300.ms);
  }

  // === صف مصدر واحد ===
  Widget _sourceRow(
    SourceItem source,
    int index, {
    required bool isBestConversion,
    required bool isHighestRevenue,
  }) {
    final isSelected = _selectedIndex == index;
    final gold = AppColors.classicGold(_dark);

    return GestureDetector(
      onTap: () => setState(
        () => _selectedIndex = _selectedIndex == index ? null : index,
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.gold.withValues(alpha: _dark ? 0.12 : 0.08)
              : (_dark
                    ? AppColors.classicDarkCard
                    : AppColors.classicLightCard),
          borderRadius: AppRadius.all(AppRadius.md),
          border: Border.all(
            color: isSelected
                ? AppColors.gold.withValues(alpha: 0.65)
                : AppColors.classicBorder(_dark),
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // الترتيب + الاسم + الشارات
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _rankBadge(index),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        source.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.classicText(_dark),
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      if (isBestConversion || isHighestRevenue) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (isBestConversion)
                              _badge(
                                Icons.emoji_events_rounded,
                                'أفضل تحويل',
                                filled: true,
                              ),
                            if (isHighestRevenue)
                              _badge(
                                Icons.payments_rounded,
                                'أعلى إيراد',
                                filled: false,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // شريط التحويل + بلاطة أيقونة المنصة بجانبه
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'نسبة التحويل',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.classicHint(_dark),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${source.conversionRate.toStringAsFixed(0)}%',
                            style: TextStyle(
                              color: isBestConversion
                                  ? gold
                                  : (_dark
                                        ? AppColors.classicText(_dark)
                                        : AppColors.navy),
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _conversionBar(
                        source.conversionRate,
                        goldBar: isBestConversion,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _brandTile('${source.icon ?? ''} ${source.name}'),
              ],
            ),
            const SizedBox(height: 12),
            // كل البيانات — شبكة موسومة، الفارغ مخفي
            _dataGrid([
              _Cell('الفرص', _group(source.total)),
              if (source.won > 0)
                _Cell(
                  'مكسبة',
                  _group(source.won),
                  color: AppColors.classicSuccess(_dark),
                ),
              if (source.lost > 0)
                _Cell(
                  'خاسرة',
                  _group(source.lost),
                  color: AppColors.classicError(_dark),
                ),
              if (source.expectedRevenue > 0)
                _Cell(
                  'الإيراد المتوقع',
                  _money(source.expectedRevenue),
                  color: gold,
                ),
              if (source.actualRevenue > 0)
                _Cell(
                  'الإيراد الفعلي',
                  _money(source.actualRevenue),
                  color: gold,
                ),
              if (source.avgCloseTime > 0)
                _Cell('وقت الإغلاق', '${_group(source.avgCloseTime)} يوم'),
            ]),
          ],
        ),
      ),
    ).animate().fadeIn(
      delay: Duration(milliseconds: 80 * index),
      duration: 400.ms,
    );
  }

  Widget _rankBadge(int index) {
    final first = index == 0;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: first ? AppColors.gold : AppColors.classicInner(_dark),
        shape: BoxShape.circle,
        border: Border.all(
          color: first ? AppColors.gold : AppColors.classicBorder(_dark),
        ),
      ),
      child: Text(
        '${index + 1}',
        style: TextStyle(
          color: first ? AppColors.navy : AppColors.classicText2(_dark),
          fontSize: 13,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }

  Widget _badge(IconData icon, String label, {required bool filled}) {
    final bg = filled
        ? AppColors.gold
        : (_dark ? AppColors.classicDarkInner : AppColors.navy);
    final fg = filled
        ? AppColors.navy
        : (_dark ? AppColors.classicGoldChampagne : AppColors.classicLightBg);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: filled
            ? null
            : Border.all(
                color: AppColors.gold.withValues(alpha: _dark ? 0.55 : 0.0),
              ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _conversionBar(double rate, {required bool goldBar}) {
    final factor = (rate / 100).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Stack(
        children: [
          Container(height: 9, color: AppColors.classicInner(_dark)),
          FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: factor == 0 ? 0.0 : factor.clamp(0.03, 1.0),
            child: Container(
              height: 9,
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
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // === شبكة بيانات موسومة — آمنة عند خط 1.6 وعرض 360 ===
  Widget _dataGrid(List<_Cell> cells) {
    if (cells.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = cells.length < 3 ? cells.length : 3;
        final cellWidth = (constraints.maxWidth - 8 * (cols - 1)) / cols;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: cells.map((cell) {
            return SizedBox(
              width: cellWidth,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.classicInner(_dark)
                      .withValues(alpha: _dark ? 0.65 : 0.75),
                  borderRadius: AppRadius.all(AppRadius.sm),
                  border: Border.all(
                    color: AppColors.classicBorder(_dark)
                        .withValues(alpha: 0.7),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cell.label,
                      style: TextStyle(
                        color: AppColors.classicHint(_dark),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        cell.value,
                        maxLines: 1,
                        style: TextStyle(
                          color: cell.color ?? AppColors.classicText(_dark),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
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

  // === ملخص: أفضل تحويل / أسرع إغلاق / إجمالي الإيراد ===
  Widget _insights(
    SourceItem bestConversion,
    List<SourceItem> fastestClose,
    double totalRevenue,
  ) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_dark)
            .withValues(alpha: _dark ? 0.5 : 0.6),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(_dark)),
      ),
      child: Column(
        children: [
          _insightRow(
            Icons.emoji_events_rounded,
            'أفضل تحويل',
            '${bestConversion.name} (${bestConversion.conversionRate.toStringAsFixed(0)}%)',
          ),
          if (fastestClose.isNotEmpty) ...[
            const SizedBox(height: 8),
            _insightRow(
              Icons.bolt_rounded,
              'أسرع إغلاق',
              '${fastestClose.first.name} (${_group(fastestClose.first.avgCloseTime)} يوم)',
            ),
          ],
          if (totalRevenue > 0) ...[
            const SizedBox(height: 8),
            _insightRow(
              Icons.payments_rounded,
              'إجمالي الإيراد',
              _money(totalRevenue),
            ),
          ],
        ],
      ),
    );
  }

  Widget _insightRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.classicGold(_dark)),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            color: AppColors.classicText2(_dark),
            fontSize: 12.5,
            height: 1.3,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              color: AppColors.classicText(_dark),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }

  // === أيقونة منصة موحدة (تطبيع FB / IG / WA وغيرها) ===
  Widget _brandTile(String rawName) {
    final brand = _brandFor(rawName);
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.classicInner(_dark),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(_dark)),
      ),
      child: brand.fa != null
          ? FaIcon(brand.fa, color: brand.color, size: 20)
          : Icon(brand.icon, color: brand.color, size: 20),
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

  // === تنسيق أرقام وأموال: فواصل آلاف + ج.م، بلا اختصارات ===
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

  String _money(double amount) => '${_group(amount.round())} ج.م';
}

class _Cell {
  final String label;
  final String value;
  final Color? color;

  const _Cell(this.label, this.value, {this.color});
}

class _Brand {
  final FaIconData? fa;
  final IconData? icon;
  final Color color;

  const _Brand.fa(this.fa, this.color) : icon = null;
}
