import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/factory_reports_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'manufacturing_common.dart';
import 'plan_detail_screen.dart';

/// بلاطة مؤشر علوية خاصة بهذه الشاشة: أيقونة الحالة في مربع
/// ملوّن، وعنوان يلتف على سطرين، وعدد كبير واضح، وخط سفلي
/// بلون الحالة (ذهبي للمختارة على كحلي). الارتفاع ذاتي
/// بالكامل: لا ارتفاع ولا نسبة ثابتة، وسطرا العنوان وسطر
/// العدد محجوزة بحد أدنى متناسب مع مقياس خط الإعدادات،
/// فتتساوى المؤشرات الأربعة عرضًا وارتفاعًا عند أي مقياس
/// ولا يفيض المحتوى ولا يُقص. لم تُمس البلاطة المشتركة
/// لأن شاشات أخرى تضعها في صف تمرير أفقي وصف ثلاثي ضيق.
class _DashStatTile extends StatelessWidget {
  final String label;
  final int count;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _DashStatTile({
    required this.label,
    required this.count,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor =
        selected ? AppColors.classicText(true) : AppColors.classicText2(isDark);
    final countColor =
        selected ? AppColors.classicText(true) : AppColors.classicText(isDark);
    final iconColor = selected ? AppColors.gold : color;
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label: $count',
      child: ExcludeSemantics(
        child: Material(
          color: selected ? AppColors.navy : AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.md),
                // عرض حد ثابت في الحالتين حتى لا يختلف ارتفاع
                // المختارة عن غيرها بفارق عرض الحد.
                border: Border.all(
                  color: selected
                      ? AppColors.gold.withValues(alpha: 0.65)
                      : AppColors.classicBorder(isDark),
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    // سطرا عنوان محجوزان بمقياس الخط (+هامش تقريب
                    // مقاييس الخط) فلا تتفاوت البلاطات بين عنوان
                    // من سطر وآخر من سطرين.
                    constraints: BoxConstraints(
                      minHeight: scaler.scale(12.5) * 1.35 * 2 + 4,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: iconColor.withValues(
                              alpha: selected ? 0.18 : 0.13,
                            ),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Icon(icon, size: 17, color: iconColor),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 2,
                            softWrap: true,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: labelColor,
                                  fontSize: 12.5,
                                  height: 1.35,
                                  fontWeight: selected
                                      ? FontWeight.w900
                                      : FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 7),
                  ConstrainedBox(
                    // سطر العدد محجوز بمقياس الخط أيضًا، فلو صغّر
                    // FittedBox عددًا ضخمًا ليلائم العرض لا ينكمش
                    // ارتفاع البلاطة عن جاراتها.
                    constraints: BoxConstraints(
                      minHeight: scaler.scale(25) * 1.15,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        '$count',
                        maxLines: 1,
                        softWrap: false,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(
                              color: countColor,
                              fontSize: 25,
                              height: 1.15,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                    ),
                  ),
                  Container(
                    width: 24,
                    height: 3,
                    margin: const EdgeInsets.only(top: 6),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.gold
                          : color.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// متابعة التصنيع — كل أمر تنفيذ وصيانة: مرحلته الحالية، وما
/// اكتمل منها، وما تبقّى، والتأخير، بأوضاع العرض الأربعة كما
/// في بلازور (بطاقات وتقويم وبورد وتايم لاين، والافتراضي
/// البورد). لا مبالغ في أي صف.
class ProductionDashboardScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const ProductionDashboardScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<ProductionDashboardScreen> createState() =>
      _ProductionDashboardScreenState();
}

class _ProductionDashboardScreenState extends State<ProductionDashboardScreen> {
  final FactoryReportsService _service = FactoryReportsService();
  final TextEditingController _search = TextEditingController();

  Map<String, dynamic>? _dashboard;
  bool _loading = true;
  String? _error;

  String _view = 'board';
  String _filter = 'all';
  String? _quality;
  late DateTime _month;
  late DateTime _windowStart;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  DateTime get _today {
    final parsed = mDateTime(_dashboard?['today']);
    final now = DateTime.now();
    return parsed == null
        ? DateTime(now.year, now.month, now.day)
        : DateTime(parsed.year, parsed.month, parsed.day);
  }

  List<Map<String, dynamic>> get _rows => mList(_dashboard?['rows']);

  List<Map<String, dynamic>> get _visible {
    final query = _normalize(_search.text);
    final rows = _rows.where((row) {
      switch (_filter) {
        case 'running':
          if (mStr(row['state']) != 'قيد التشغيل') return false;
        case 'quality':
          if (mStr(row['state']) != 'بانتظار الجودة') return false;
        case 'late':
          if (!mBool(row['late'])) return false;
      }
      if (_quality != null &&
          !(row['qualityNames'] is List &&
              (row['qualityNames'] as List)
                  .any((q) => mStr(q) == _quality))) {
        return false;
      }
      if (query.isNotEmpty) {
        final haystack = _normalize(
          '${mStr(row['customerName'])} ${mStr(row['number'])} '
          '${mStr(row['currentStage'])} ${mStr(row['people'])} '
          '${mStr(row['invoiceNumber'])}',
        );
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final late = (mBool(b['late']) ? 1 : 0) - (mBool(a['late']) ? 1 : 0);
        if (late != 0) return late;
        final ad = mDateTime(a['dueDate']) ?? DateTime(2100);
        final bd = mDateTime(b['dueDate']) ?? DateTime(2100);
        return ad.compareTo(bd);
      });
    return rows;
  }

  /// تطبيع بحث عربي كما في بلازور والخادم.
  String _normalize(String input) {
    var text = input
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp('[ئؤ]'), 'ء')
        .replaceAll(RegExp('[ـً-ٰٟ]'), '')
        .toLowerCase();
    text = text.replaceAllMapped(RegExp('[٠-٩]'), (m) {
      return '${m.group(0)!.codeUnitAt(0) - 0x0660}';
    });
    text = text.replaceAllMapped(RegExp('[۰-۹]'), (m) {
      return '${m.group(0)!.codeUnitAt(0) - 0x06f0}';
    });
    return text.trim();
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    _windowStart = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 1));
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _dashboard = mMap(snapshot['dashboard']);
      _view = mStr(snapshot['view'], 'board');
      _filter = mStr(snapshot['filter'], 'all');
      final today = _today;
      _month = DateTime(today.year, today.month, 1);
      _windowStart = today.subtract(const Duration(days: 1));
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dashboard = await _service.getProductionDashboard();
      if (!mounted) return;
      setState(() {
        _dashboard = dashboard;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (_dashboard != null) {
        // فشل تحديث مع بيانات سابقة: يبقى المحتوى ويُعلن عنه.
        setState(() => _loading = false);
        mSnack(
          context,
          'تعذر التحديث — تُعرض آخر بيانات محفوظة',
          error: true,
        );
        return;
      }
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openRow(Map<String, dynamic> row) async {
    final planId = mInt(row['planId']);
    if (planId <= 0) {
      mSnack(context, 'لا خطة إنتاج لهذا الأمر بعد');
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlanDetailScreen(
          planId: planId,
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
    if (mounted && !_isDebug) _load();
  }

  void _reset() {
    setState(() {
      _filter = 'all';
      _quality = null;
      _search.clear();
      final today = _today;
      _month = DateTime(today.year, today.month, 1);
      _windowStart = today.subtract(const Duration(days: 1));
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.productionDashboard),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'متابعة التصنيع',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      body: _loading && _dashboard == null
          ? const AppLoading(message: 'جارٍ تحميل متابعة التصنيع…')
          : _error != null && _dashboard == null
              ? AppError(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  color: AppColors.classicGold(isDark),
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    children: _content(context),
                  ),
                ),
    );
  }

  List<Widget> _content(BuildContext context) {
    final isDark = _isDark;
    final dashboard = _dashboard ?? const <String, dynamic>{};
    final counts = mMap(dashboard['counts']);
    final visible = _visible;
    return [
      mAnchor(
        context,
        icon: Icons.dashboard_rounded,
        title: 'متابعة التصنيع',
        subtitle: 'كل أمر تنفيذ وصيانة: مرحلته الحالية، وما '
            'اكتمل منها، وما تبقّى، والتأخير. اليوم '
            '${mDate(mApiDate(_today))}.',
      ),
      const SizedBox(height: 12),
      // مؤشرات علوية بصفين ذاتيي الارتفاع: لا شبكة بارتفاع
      // محسوب ولا نسبة ثابتة، فالبلاطة تكبر مع مقياس خط
      // الإعدادات ولا يفيض محتواها أبدًا، والأربع متساوية
      // العرض والارتفاع ببنية البلاطة نفسها.
      _statRow(
        _DashStatTile(
          label: 'قيد التشغيل الآن',
          count: mInt(counts['running']),
          icon: Icons.play_circle_rounded,
          color: AppColors.classicInfo(isDark),
          selected: _filter == 'running',
          onTap: () => setState(() => _filter = 'running'),
        ),
        _DashStatTile(
          label: 'بانتظار الجودة',
          count: mInt(counts['quality']),
          icon: Icons.hourglass_top_rounded,
          color: AppColors.classicWarning(isDark),
          selected: _filter == 'quality',
          onTap: () => setState(() => _filter = 'quality'),
        ),
      ),
      const SizedBox(height: 8),
      _statRow(
        _DashStatTile(
          label: 'متأخر',
          count: mInt(counts['late']),
          icon: Icons.warning_amber_rounded,
          color: AppColors.classicError(isDark),
          selected: _filter == 'late',
          onTap: () => setState(() => _filter = 'late'),
        ),
        _DashStatTile(
          label: 'الكل',
          count: mInt(counts['all']),
          icon: Icons.view_list_rounded,
          color: AppColors.classicGold(isDark),
          selected: _filter == 'all',
          onTap: () => setState(() => _filter = 'all'),
        ),
      ),
      const SizedBox(height: 12),
      MSegmented(
        options: const [
          ('cards', 'بطاقات', Icons.view_agenda_rounded),
          ('calendar', 'تقويم', Icons.calendar_month_rounded),
          ('board', 'البورد', Icons.view_column_rounded),
          ('timeline', 'تايم لاين', Icons.view_timeline_rounded),
        ],
        value: _view,
        onChanged: (v) => setState(() => _view = v),
      ),
      const SizedBox(height: 12),
      MSearchBar(
        controller: _search,
        hint: 'بحث باسم العميل أو رقم الأمر أو المرحلة أو الموظف',
        onSearch: () => setState(() {}),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: MDropdown(
              label: 'مسؤول الجودة',
              value: _quality,
              options: (dashboard['qualityOptions'] is List
                      ? dashboard['qualityOptions'] as List
                      : const [])
                  .map((q) => mStr(q))
                  .where((q) => q.isNotEmpty)
                  .toList(),
              hint: 'كل المسؤولين',
              onChanged: (v) => setState(() => _quality = v),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 24),
              child: MActionButton(
                label: 'إعادة تعيين',
                icon: Icons.restart_alt_rounded,
                color: AppColors.classicText2(isDark),
                onTap: _reset,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _legend(context, visible.length),
      if (_hasOps(dashboard)) ...[
        const SizedBox(height: 12),
        _opsStrip(context, dashboard),
      ],
      const SizedBox(height: 14),
      if (_loading) ...[
        LinearProgressIndicator(color: AppColors.classicGold(isDark)),
        const SizedBox(height: 12),
      ],
      if (visible.isEmpty)
        const AppEmpty(
          message: 'لا أوامر مطابقة للفلاتر الحالية',
          hint: 'غيّر الحالة أو البحث أو مسؤول الجودة',
          icon: Icons.search_off_rounded,
        )
      else
        switch (_view) {
          'calendar' => _calendarView(context, visible),
          'board' => _boardView(context, visible),
          'timeline' => _timelineView(context, visible),
          _ => _cardsView(context, visible),
        },
    ];
  }

  bool _hasOps(Map<String, dynamic> dashboard) =>
      mStr(dashboard['bottleneck']).isNotEmpty ||
      mInt(dashboard['openExcuses']) > 0 ||
      mList(dashboard['loads']).isNotEmpty;

  /// صف مؤشرين متساويي العرض بارتفاع ذاتي من محتوى البلاطتين.
  Widget _statRow(Widget first, Widget second) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 8),
          Expanded(child: second),
        ],
      );

  Widget _legend(BuildContext context, int visibleCount) {
    final isDark = _isDark;
    Widget dot(Color color, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                  ),
            ),
          ],
        );
    return Wrap(
      spacing: 14,
      runSpacing: 7,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        dot(AppColors.classicSuccess(isDark), 'اكتملت'),
        dot(AppColors.classicInfo(isDark), 'الآن'),
        dot(AppColors.classicWarning(isDark), 'جودة'),
        dot(AppColors.classicHint(isDark), 'لم تبدأ'),
        dot(AppColors.classicError(isDark), 'متأخر'),
        Text(
          'الظاهر: $visibleCount',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.classicGold(isDark),
                fontWeight: FontWeight.w900,
                fontSize: 11.5,
              ),
        ),
      ],
    );
  }

  Widget _opsStrip(BuildContext context, Map<String, dynamic> dashboard) {
    final isDark = _isDark;
    final loads = mList(dashboard['loads']);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mStr(dashboard['bottleneck']).isNotEmpty)
            Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.classicError(isDark),
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'عنق الزجاجة: ${mStr(dashboard['bottleneck'])}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                  ),
                ),
              ],
            ),
          if (mInt(dashboard['openExcuses']) > 0) ...[
            const SizedBox(height: 7),
            Row(
              children: [
                Icon(
                  Icons.report_problem_rounded,
                  color: AppColors.classicWarning(isDark),
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تعذر مفتوح: ${mInt(dashboard['openExcuses'])}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                  ),
                ),
              ],
            ),
          ],
          if (loads.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'حمل الموظف الآن',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final load in loads)
                  _badge(MChip(
                    label: '${mStr(load['name'])} (${mInt(load['count'])})',
                    active: _search.text == mStr(load['name']),
                    icon: Icons.person_rounded,
                    onTap: () => setState(() {
                      _search.text = mStr(load['name']);
                    }),
                  ), 220),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// شارة بعرض أقصى حتى لا تنكسر مرونتها داخل Wrap.
  Widget _badge(Widget badge, [double maxWidth = 190]) =>
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: badge,
      );

  Color _barColor(String css) {
    final isDark = _isDark;
    return switch (css) {
      'late' => AppColors.classicError(isDark),
      'live' => AppColors.classicInfo(isDark),
      'done' => AppColors.classicSuccess(isDark),
      'wait' => AppColors.classicWarning(isDark),
      _ => AppColors.classicHint(isDark),
    };
  }

  Color _stateColor(String state) {
    final isDark = _isDark;
    return switch (state) {
      'قيد التشغيل' => AppColors.classicInfo(isDark),
      'بانتظار الجودة' || 'بانتظار الاعتماد' => AppColors.classicWarning(isDark),
      'مكتمل' => AppColors.classicSuccess(isDark),
      _ => AppColors.classicHint(isDark),
    };
  }

  // ═══ بطاقات ═══

  Widget _cardsView(BuildContext context, List<Map<String, dynamic>> rows) {
    return Column(
      children: [
        for (final row in rows) ...[
          _rowCard(context, row),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _rowCard(BuildContext context, Map<String, dynamic> row) {
    final isDark = _isDark;
    final bars = mList(row['bars']);
    final complete = mStr(row['state']) == 'مكتمل';
    final verdict = mBool(row['late'])
        ? 'متأخر'
        : complete
            ? 'مكتمل'
            : 'في الموعد';
    final verdictColor = mBool(row['late'])
        ? AppColors.classicError(isDark)
        : complete
            ? AppColors.classicSuccess(isDark)
            : AppCharts.series(6, isDark: isDark);
    return Material(
      color: AppColors.classicCard(isDark),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: () => _openRow(row),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: mBool(row['late'])
                  ? AppColors.classicError(isDark).withValues(alpha: 0.45)
                  : AppColors.classicBorder(isDark),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 54,
                    height: 54,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: (mNum(row['ring']) / 100).clamp(0, 1),
                          strokeWidth: 6,
                          color: AppColors.classicGold(isDark),
                          backgroundColor: AppColors.classicInner(isDark),
                        ),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${mInt(row['passed'])}/'
                                '${mInt(row['stageCount'])}',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                    color: AppColors.classicText(isDark),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mStr(row['customerName'], 'عميل'),
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                color: AppColors.classicText(isDark),
                                fontWeight: FontWeight.w900,
                                fontSize: 15.5,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 7,
                          runSpacing: 6,
                          children: [
                            _badge(StatusBadge(
                              label: mStr(row['number']),
                              color: AppColors.navy,
                              icon: Icons.receipt_long_rounded,
                              small: true,
                            )),
                            if (mBool(row['isMaintenance']))
                              _badge(mMaintenanceBadge(isDark)),
                            if (mInt(row['excuseCount']) > 0)
                              _badge(StatusBadge(
                                label: 'تعذر ${mInt(row['excuseCount'])}',
                                color: AppColors.classicWarning(isDark),
                                icon: Icons.report_problem_rounded,
                                small: true,
                              )),
                            _badge(StatusBadge(
                              label: mStr(row['state']),
                              color: _stateColor(mStr(row['state'])),
                              icon: Icons.factory_rounded,
                              small: true,
                            )),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      StatusBadge(
                        label: verdict,
                        color: verdictColor,
                        icon: mBool(row['late'])
                            ? Icons.warning_amber_rounded
                            : Icons.verified_rounded,
                        small: true,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        mStr(row['remainText']),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: verdictColor,
                              fontWeight: FontWeight.w900,
                              fontSize: 11.5,
                            ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                mStr(row['sentence']),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      height: 1.55,
                      fontSize: 13.5,
                    ),
              ),
              if (mStr(row['workerLine']).isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  mStr(row['workerLine']),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
              if (mStr(row['alert']).isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.classicError(isDark)
                        .withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.classicError(isDark),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          mStr(row['alert']),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: AppColors.classicError(isDark),
                                fontWeight: FontWeight.w800,
                                height: 1.45,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  _metric(
                    context,
                    'المرحلة الآن',
                    mStr(row['currentStage'], 'لا توجد مرحلة'),
                  ),
                  _metric(
                    context,
                    'اكتملت',
                    '${mInt(row['passed'])} من ${mInt(row['stageCount'])}',
                  ),
                  _metric(
                    context,
                    mBool(row['late']) ? 'التأخير' : 'الباقي',
                    mStr(row['remainText']),
                  ),
                  _metric(context, 'تاريخ التنفيذ', mDate(row['dueDate'])),
                ],
              ),
              const SizedBox(height: 12),
              if (bars.isEmpty)
                Text(
                  'لا توجد مراحل على الخطة. اضغط لفتحها.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontWeight: FontWeight.w700,
                      ),
                )
              else ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final bar in bars) ...[
                        _stageNode(context, bar),
                        const SizedBox(width: 7),
                      ],
                      if (mBool(row['parallel']))
                        StatusBadge(
                          label: 'متوازي / بالأطول',
                          color: AppColors.classicInfo(isDark),
                          icon: Icons.call_split_rounded,
                          small: true,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _ganttTrack(context, row, bars),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _metric(BuildContext context, String label, String value) {
    final isDark = _isDark;
    final scaler = MediaQuery.textScalerOf(context);
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Column(
          children: [
            // سطرا عنوان وقيمة محجوزان بمقياس الخط: النص يلتف
            // بدل أن يصغر حتى لا يُقرأ، والمربعات الأربعة
            // متساوية الارتفاع عند أي مقياس.
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: scaler.scale(11) * 1.3 * 2 + 4,
              ),
              child: Center(
                child: Text(
                  label,
                  maxLines: 2,
                  softWrap: true,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                        height: 1.3,
                      ),
                ),
              ),
            ),
            const SizedBox(height: 3),
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: scaler.scale(11.5) * 1.3 * 2 + 4,
              ),
              child: Center(
                child: Text(
                  value,
                  maxLines: 2,
                  softWrap: true,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w900,
                        fontSize: 11.5,
                        height: 1.3,
                      ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stageNode(BuildContext context, Map<String, dynamic> bar) {
    final color = _barColor(mStr(bar['css']));
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Container(
      // العرض يكبر مع مقياس الخط (الصف أفقي التمرير أصلًا).
      width: 92 * textScale.clamp(1.0, 1.5),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: color,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${mInt(bar['index'])}',
                  style:
                      Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.classicText(true),
                      fontWeight: FontWeight.w900,
                      fontSize: 11,
                    ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              mStr(bar['name']),
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: AppColors.classicText(_isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
            ),
          ),
          Text(
            mStr(bar['stateText']),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                  height: 1.3,
                ),
          ),
        ],
      ),
    );
  }

  Widget _ganttTrack(
    BuildContext context,
    Map<String, dynamic> row,
    List<Map<String, dynamic>> bars,
  ) {
    final isDark = _isDark;
    final lanes = mInt(row['laneCount']).clamp(1, 6);
    final ticks = (row['ticks'] is List ? row['ticks'] as List : const [])
        .map((t) => mStr(t))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return SizedBox(
              height: lanes * 24.0 + 8,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.classicInner(isDark),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                    ),
                  ),
                  for (final bar in bars)
                    Positioned(
                      right: (mNum(bar['leftPct']) / 100) * width,
                      width: ((mNum(bar['widthPct']) / 100) * width)
                          .clamp(14, width),
                      top: 4 + mInt(bar['lane']) * 24,
                      height: 18,
                      child: Tooltip(
                        message: '${mStr(bar['name'])}: '
                            '${mStr(bar['startText'])} — ${mStr(bar['endText'])}'
                            ' · ${mStr(bar['stateText'])}'
                            ' · الموظف ${mStr(bar['worker'])}'
                            ' · الجودة ${mStr(bar['quality'])}'
                            '${mStr(bar['lateText']).isEmpty ? '' : ' · ${mStr(bar['lateText'])}'}',
                        child: Container(
                          decoration: BoxDecoration(
                            color: _barColor(mStr(bar['css']))
                                .withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: _barColor(mStr(bar['css'])),
                            ),
                          ),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: FractionallySizedBox(
                              widthFactor:
                                  (mNum(bar['fill']) / 100).clamp(0, 1),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: _barColor(mStr(bar['css'])),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (mBool(row['showToday']))
                    Positioned(
                      right: (mNum(row['todayPct']) / 100) * width,
                      top: 0,
                      bottom: 0,
                      child: Container(
                        width: 2,
                        color: AppColors.classicGold(isDark),
                      ),
                    ),
                  Positioned(
                    right: (mNum(row['duePct']) / 100) * width,
                    top: 0,
                    bottom: 0,
                    child: Container(
                      width: 2,
                      color: AppColors.classicError(isDark),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 5),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final tick in ticks)
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tick,
                    maxLines: 1,
                    softWrap: false,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.classicHint(isDark),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            _legendDot(context, AppColors.classicGold(isDark), 'اليوم'),
            const SizedBox(width: 14),
            _legendDot(context, AppColors.classicError(isDark), 'التنفيذ'),
          ],
        ),
      ],
    );
  }

  Widget _legendDot(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 14, height: 3, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.classicText2(_isDark),
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
        ),
      ],
    );
  }

  // ═══ تقويم ═══

  Widget _calendarView(BuildContext context, List<Map<String, dynamic>> rows) {
    final isDark = _isDark;
    final first = DateTime(_month.year, _month.month, 1);
    // الأسبوع يبدأ السبت كما في بلازور
    final offset = (first.weekday + 1) % 7;
    final start = first.subtract(Duration(days: offset));
    final days = List.generate(42, (i) => start.add(Duration(days: i)));
    const weekdays = ['السبت', 'الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'];
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'الشهر السابق',
                icon: const Icon(Icons.chevron_right_rounded),
                color: AppColors.classicGold(isDark),
                onPressed: () => setState(
                  () => _month = DateTime(_month.year, _month.month - 1, 1),
                ),
              ),
              Expanded(
                child: Text(
                  '${_month.year}/${_month.month.toString().padLeft(2, '0')}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  final today = _today;
                  _month = DateTime(today.year, today.month, 1);
                }),
                child: const Text('اليوم'),
              ),
              IconButton(
                tooltip: 'الشهر التالي',
                icon: const Icon(Icons.chevron_left_rounded),
                color: AppColors.classicGold(isDark),
                onPressed: () => setState(
                  () => _month = DateTime(_month.year, _month.month + 1, 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final day in weekdays)
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      day,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.classicHint(isDark),
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          for (var week = 0; week < 6; week++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var d = 0; d < 7; d++)
                  Expanded(
                    child: _calendarCell(
                      context,
                      days[week * 7 + d],
                      rows,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 4),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _legendDot(context, AppColors.classicGold(isDark), 'تسليم'),
              _legendDot(context, AppColors.classicInfo(isDark), 'بداية مرحلة'),
              _legendDot(context, AppColors.classicError(isDark), 'متأخر'),
              _legendDot(context, AppColors.classicHint(isDark), 'الجمعة'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _calendarCell(
    BuildContext context,
    DateTime day,
    List<Map<String, dynamic>> rows,
  ) {
    final isDark = _isDark;
    final inMonth = day.month == _month.month;
    final isToday = _sameDay(day, _today);
    final isFriday = day.weekday == DateTime.friday;
    final chips = <(String, Color, Map<String, dynamic>)>[];
    for (final row in rows) {
      final due = mDateTime(row['dueDate']);
      if (due != null && _sameDay(due, day)) {
        chips.add((
          'تسليم · ${mStr(row['customerName'])}',
          AppColors.classicGold(isDark),
          row,
        ));
      }
      if (isToday && mBool(row['late'])) {
        chips.add((
          'متأخر · ${mStr(row['customerName'])}',
          AppColors.classicError(isDark),
          row,
        ));
      }
      for (final bar in mList(row['bars'])) {
        final plannedStart = mDateTime(bar['plannedStart']);
        if (plannedStart != null && _sameDay(plannedStart, day)) {
          chips.add((
            '${mStr(bar['name'])} · ${mStr(row['customerName'])}',
            AppCharts.series(mInt(bar['index']), isDark: isDark),
            row,
          ));
        }
      }
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      constraints: const BoxConstraints(minHeight: 86),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: isToday
            ? AppColors.classicGold(isDark).withValues(alpha: 0.12)
            : AppColors.classicInner(isDark)
                .withValues(alpha: inMonth ? 1 : 0.45),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: isToday
              ? AppColors.classicGold(isDark)
              : AppColors.classicBorder(isDark),
          style: isFriday ? BorderStyle.solid : BorderStyle.solid,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${day.day}',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: inMonth
                      ? AppColors.classicText(isDark)
                      : AppColors.classicHint(isDark),
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                ),
          ),
          const SizedBox(height: 4),
          for (final chip in chips.take(5)) ...[
            Material(
              color: chip.$2.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(5),
              child: InkWell(
                onTap: () => _openRow(chip.$3),
                borderRadius: BorderRadius.circular(5),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 3,
                  ),
                  child: Text(
                    chip.$1,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: chip.$2,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          height: 1.25,
                        ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 3),
          ],
          if (chips.length > 5)
            Text(
              '+${chips.length - 5} حركات أخرى',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
            ),
        ],
      ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  // ═══ بورد وتايم لاين (نافذة 14 يومًا) ═══

  Widget _windowNav(BuildContext context, String title) {
    final isDark = _isDark;
    final end = _windowStart.add(const Duration(days: 13));
    return Row(
      children: [
        IconButton(
          tooltip: 'الفترة السابقة',
          icon: const Icon(Icons.chevron_right_rounded),
          color: AppColors.classicGold(isDark),
          onPressed: () => setState(
            () => _windowStart =
                _windowStart.subtract(const Duration(days: 14)),
          ),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5,
                    ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${mDate(mApiDate(_windowStart))} — ${mDate(mApiDate(end))}',
                  maxLines: 1,
                  softWrap: false,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => setState(
            () => _windowStart =
                _today.subtract(const Duration(days: 1)),
          ),
          child: const Text('اليوم'),
        ),
        IconButton(
          tooltip: 'الفترة التالية',
          icon: const Icon(Icons.chevron_left_rounded),
          color: AppColors.classicGold(isDark),
          onPressed: () => setState(
            () => _windowStart = _windowStart.add(const Duration(days: 14)),
          ),
        ),
      ],
    );
  }

  List<DateTime> get _windowDays =>
      List.generate(14, (i) => _windowStart.add(Duration(days: i)));

  Widget _boardView(BuildContext context, List<Map<String, dynamic>> rows) {
    final isDark = _isDark;
    final columns = <String>[];
    for (final row in rows) {
      for (final bar in mList(row['bars'])) {
        final name = mStr(bar['name']);
        if (name.isNotEmpty && !columns.contains(name)) columns.add(name);
      }
    }
    if (columns.isEmpty) {
      return const AppEmpty(
        message: 'لا مراحل مؤرخة على البورد',
        hint: 'المراحل بلا تواريخ تظهر في البطاقات',
        icon: Icons.view_column_rounded,
      );
    }
    // الأعمدة تكبر مع مقياس الخط (الجدول أفقي التمرير أصلًا)
    // حتى لا تُقص أسماء المراحل عند خط كبير.
    final widthScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.4);
    final dayWidth = 76.0 * widthScale;
    final stageWidth = 132.0 * widthScale;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _windowNav(context, 'البورد — التواريخ × المراحل'),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(width: dayWidth),
                    for (var i = 0; i < columns.length; i++)
                      Container(
                        width: stageWidth,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: AppCharts.series(i, isDark: isDark)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          columns[i],
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(
                                color: AppCharts.series(i, isDark: isDark),
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final day in _windowDays) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: dayWidth,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: _sameDay(day, _today)
                              ? AppColors.classicGold(isDark)
                                  .withValues(alpha: 0.16)
                              : AppColors.classicInner(isDark),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: _sameDay(day, _today)
                              ? Border.all(
                                  color: AppColors.classicGold(isDark),
                                )
                              : null,
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${day.day}/${day.month}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelLarge
                                  ?.copyWith(
                                    color: AppColors.classicText(isDark),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                            ),
                            Text(
                              _weekday(day),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: AppColors.classicHint(isDark),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      for (final column in columns)
                        SizedBox(
                          width: stageWidth + 6,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Column(
                              children: [
                                for (final chip in _boardChips(
                                  rows,
                                  day,
                                  column,
                                )) ...[
                                  chip,
                                  const SizedBox(height: 6),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _legendDot(context, AppColors.classicInfo(isDark), 'جارية'),
              _legendDot(context, AppColors.classicWarning(isDark), 'بانتظار اعتماد'),
              _legendDot(context, AppColors.classicError(isDark), 'متأخر — موجود فعليًا'),
              _legendDot(context, AppColors.classicHint(isDark), 'المفروض هنا'),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _boardChips(
    List<Map<String, dynamic>> rows,
    DateTime day,
    String stageName,
  ) {
    final chips = <Widget>[];
    for (final row in rows) {
      for (final bar in mList(row['bars'])) {
        if (mStr(bar['name']) != stageName) continue;
        final start = mDateTime(bar['plannedStart']);
        final end = mDateTime(bar['plannedEnd']);
        if (start == null || end == null) continue;
        final inWindow = !day.isBefore(DateTime(start.year, start.month, start.day)) &&
            !day.isAfter(DateTime(end.year, end.month, end.day));
        final isLateToday = _sameDay(day, _today) && mStr(bar['css']) == 'late';
        final isGhost = _sameDay(day, _today) &&
            mStr(bar['css']) == 'pending' &&
            !day.isBefore(DateTime(start.year, start.month, start.day));
        if (!inWindow && !isLateToday && !isGhost) continue;
        final tags = <String>[
          if (isLateToday) 'موجود فعليًا · متأخر',
          if (isGhost && !inWindow) 'المفروض هنا',
          if (mStr(bar['css']) == 'wait') 'بانتظار اعتماد الجودة/الإدارة',
          if (mInt(row['excuseCount']) > 0) 'تعذر مفتوح',
        ];
        chips.add(
          _boardChip(context, row, bar, tags),
        );
      }
    }
    return chips;
  }

  Widget _boardChip(
    BuildContext context,
    Map<String, dynamic> row,
    Map<String, dynamic> bar,
    List<String> tags,
  ) {
    final isDark = _isDark;
    final color = _barColor(mStr(bar['css']));
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        onTap: () => _openRow(row),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mStr(row['customerName']),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontWeight: FontWeight.w900,
                      fontSize: 11.5,
                      height: 1.3,
                    ),
              ),
              Text(
                '${mStr(row['number'])} · ${mStr(bar['worker'])}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.classicText2(isDark),
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
              ),
              for (final tag in tags)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    tag,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                        ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _timelineView(BuildContext context, List<Map<String, dynamic>> rows) {
    final isDark = _isDark;
    final widthScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.35);
    final labelWidth = 150.0 * widthScale;
    final dayWidth = 58.0 * widthScale;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _windowNav(context, 'تايم لاين — 14 يومًا'),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(width: labelWidth),
                    for (final day in _windowDays)
                      Container(
                        width: dayWidth,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: _sameDay(day, _today)
                              ? AppColors.classicGold(isDark)
                                  .withValues(alpha: 0.16)
                              : AppColors.classicInner(isDark),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${day.day}/${day.month}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelLarge
                                  ?.copyWith(
                                    color: AppColors.classicText(isDark),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 11,
                                  ),
                            ),
                            Text(
                              _weekday(day),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: AppColors.classicHint(isDark),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 9),
                for (final row in rows) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: labelWidth,
                        child: Material(
                          color: AppColors.classicInner(isDark),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          child: InkWell(
                            onTap: () => _openRow(row),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            child: Padding(
                              padding: const EdgeInsets.all(9),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    mStr(row['customerName']),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: AppColors.classicText(isDark),
                                          fontWeight: FontWeight.w900,
                                          fontSize: 12,
                                          height: 1.3,
                                        ),
                                  ),
                                  Text(
                                    '${mStr(row['number'])} · تسليم ${mDate(row['dueDate'])}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: AppColors.classicText2(isDark),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11,
                                          height: 1.35,
                                        ),
                                  ),
                                  const SizedBox(height: 5),
                                  Wrap(
                                    spacing: 5,
                                    runSpacing: 5,
                                    children: [
                                      if (mBool(row['isMaintenance']))
                                        _badge(mMaintenanceBadge(isDark), 132),
                                      if (mBool(row['late']))
                                        _badge(StatusBadge(
                                          label: 'متأخر',
                                          color: AppColors.classicError(isDark),
                                          icon: Icons.warning_amber_rounded,
                                          small: true,
                                        ), 132),
                                      if (mStr(row['state']) ==
                                          'بانتظار الجودة')
                                        _badge(StatusBadge(
                                          label: 'بانتظار اعتماد الجودة',
                                          color: AppColors.classicWarning(isDark),
                                          icon: Icons.hourglass_top_rounded,
                                          small: true,
                                        ), 132),
                                      if (mStr(row['state']) ==
                                          'بانتظار الاعتماد')
                                        _badge(StatusBadge(
                                          label: 'بانتظار اعتماد الإدارة',
                                          color: AppColors.classicWarning(isDark),
                                          icon: Icons.hourglass_top_rounded,
                                          small: true,
                                        ), 132),
                                      if (mInt(row['excuseCount']) > 0)
                                        _badge(StatusBadge(
                                          label: 'تعذر مفتوح',
                                          color: AppColors.classicWarning(isDark),
                                          icon: Icons.report_problem_rounded,
                                          small: true,
                                        ), 132),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      for (final day in _windowDays)
                        SizedBox(
                          width: dayWidth + 4,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: _timelineCell(context, row, day),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _timelineCell(
    BuildContext context,
    Map<String, dynamic> row,
    DateTime day,
  ) {
    final isDark = _isDark;
    final due = mDateTime(row['dueDate']);
    final isDelivery = due != null && _sameDay(due, day);
    final segments = <Widget>[];
    for (final bar in mList(row['bars'])) {
      final start = mDateTime(bar['plannedStart']);
      final end = mDateTime(bar['plannedEnd']);
      if (start == null || end == null) continue;
      final startDay = DateTime(start.year, start.month, start.day);
      final endDay = DateTime(end.year, end.month, end.day);
      if (day.isBefore(startDay) || day.isAfter(endDay)) continue;
      final behind = mStr(bar['css']) == 'pending' &&
          !day.isAfter(_today);
      final future = day.isAfter(_today);
      final color = _barColor(mStr(bar['css']));
      segments.add(
        Tooltip(
          message: '${mStr(bar['name'])}: ${mStr(bar['stateText'])}',
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 5),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: future ? 0.08 : 0.2),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: color.withValues(alpha: behind ? 0.9 : 0.45),
                width: behind ? 1.4 : 1,
              ),
            ),
            child: Text(
              _sameDay(day, startDay) ? mStr(bar['name']) : '·',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                    height: 1.25,
                  ),
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        if (isDelivery)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 5),
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.classicGold(isDark).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.classicGold(isDark)),
            ),
            child: Text(
              'تسليم',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.classicGold(isDark),
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                  ),
            ),
          ),
        ...segments,
        if (!isDelivery && segments.isEmpty)
          Container(
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
      ],
    );
  }

  String _weekday(DateTime day) {
    const names = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    return names[day.weekday - 1];
  }
}
