import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import '../../../services/app_colors.dart';
import '../../../services/cashbox_service.dart';
import '../../../services/permission_service.dart';
import '../providers/home_provider.dart';

/// ─────────────────────────────────────────────────────────────
///  كاروسيل المالية — التصميم المعتمد «الكلاسي الهادئ»
///  البطاقة ١ «الخزينة الرئيسية»: الرصيد بالذهبي + وارد/صادر/تحصيلات اليوم
///  البطاقة ٢ «مصروفات اليوم»: الإجمالي بالحبر + أكبر البنود (إن توفرت)
///  البطاقة ٣ «تحصيلات اليوم»: الإجمالي بالذهبي + نقدي/تحويل بنكي (إن توفرت)
///  - بطاقات بعرض الشاشة كاملًا، بلا لمحة جانبية من البطاقة التالية
///  - نقاط تنقّل أسفلها (النقطة النشطة ذهبية ممدودة)
///  - من لا يملك صلاحية رؤية المبالغ لا تظهر له البطاقات كلها
/// ─────────────────────────────────────────────────────────────
class FinanceCarousel extends StatefulWidget {
  const FinanceCarousel({super.key, this.initialPage = 0});

  /// صفحة البداية — للقطات التصميم والاختبارات فقط (0 في التشغيل)
  final int initialPage;

  @override
  State<FinanceCarousel> createState() => _FinanceCarouselState();
}

class _FinanceCarouselState extends State<FinanceCarousel> {
  late final PageController _controller =
      PageController(initialPage: widget.initialPage);
  Timer? _autoPlay;
  int _currentPage = 0;

  /// وارد/صادر اليوم من منحنى الخزينة (نفس مصدر رسم الأسبوع)
  double? _todayIn;
  double? _todayOut;

  @override
  void initState() {
    super.initState();
    _loadTodayCashflow();
    // لا تقليب تلقائي: الخزينة الرئيسية تبقى أول كارت ظاهر
    // حتى يمرّر المستخدم بنفسه (كما في المرجع).
  }

  Future<void> _loadTodayCashflow() async {
    if (!PermissionService().canView(FormNames.cashBoxDashboard)) return;
    try {
      final rows = await CashboxService.getChartData(days: 1);
      if (!mounted || rows.isEmpty) return;
      final row = rows.last;
      setState(() {
        _todayIn = _toDouble(row['TotalIn']);
        _todayOut = _toDouble(row['TotalOut']);
      });
    } catch (_) {
      // فشل الجلب يبقي الرقائق مخفية بصمت
    }
  }

  static double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse('${v ?? ''}') ?? 0;
  }

  void _startAutoPlay() {
    _autoPlay?.cancel();
    _autoPlay = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_controller.hasClients) return;
      final count = _visibleCards().length;
      if (count < 2) return;
      final next = (_currentPage + 1) % count;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 550),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _stopAutoPlay() {
    _autoPlay?.cancel();
    _autoPlay = null;
  }

  /// البطاقات الظاهرة حسب صلاحيات رؤية المبالغ المعتمدة في المشروع
  List<_FinanceCardKind> _visibleCards() {
    final perms = PermissionService();
    return [
      if (perms.canView(FormNames.cashBoxDashboard))
        _FinanceCardKind.mainCashbox,
      if (perms.canView(FormNames.expensesList))
        _FinanceCardKind.todayExpenses,
      if (perms.canView(FormNames.cashBoxDashboard))
        _FinanceCardKind.todayCollections,
    ];
  }

  @override
  void dispose() {
    _stopAutoPlay();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cards = _visibleCards();
    if (cards.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        Listener(
          onPointerDown: (_) => _stopAutoPlay(),
          onPointerUp: (_) {
            Future.delayed(const Duration(seconds: 4), () {
              if (mounted) _startAutoPlay();
            });
          },
          onPointerCancel: (_) {
            Future.delayed(const Duration(seconds: 4), () {
              if (mounted) _startAutoPlay();
            });
          },
          child: SizedBox(
            // الارتفاع يكبر مع قياس خط الإعدادات/النظام حتى لا يفيض
            // محتوى البطاقة (عنوان + إجمالي + إحصاءات) عند خط كبير.
            height: 210 *
                MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.35),
            child: PageView.builder(
              controller: _controller,
              itemCount: cards.length,
              onPageChanged: (i) {
                setState(() => _currentPage = i);
                _startAutoPlay();
              },
              itemBuilder: (context, i) => _FinanceCard(
                kind: cards[i],
                todayIn: _todayIn,
                todayOut: _todayOut,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // نقاط التنقل — النقطة النشطة ذهبية ممدودة
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < cards.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _currentPage ? 20 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _currentPage
                      ? AppColors.gold
                      : AppColors.classicBorder(
                          Theme.of(context).brightness == Brightness.dark,
                        ),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

enum _FinanceCardKind { mainCashbox, todayExpenses, todayCollections }

class _FinanceCard extends StatelessWidget {
  final _FinanceCardKind kind;
  final double? todayIn;
  final double? todayOut;

  const _FinanceCard({
    required this.kind,
    this.todayIn,
    this.todayOut,
  });

  static final NumberFormat _fmt = NumberFormat('#,##0');

  static String _num(dynamic v) {
    if (v == null) return '--';
    if (v is num) return _fmt.format(v);
    final s = v.toString();
    return s.isEmpty ? '--' : s;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final summary = context.watch<HomeProvider>().summary;
    final dateChip = DateFormat('MMMM', 'ar').format(DateTime.now());

    final String title;
    final IconData icon;
    final String total;
    final bool goldTotal;
    switch (kind) {
      case _FinanceCardKind.mainCashbox:
        title = 'الخزينة الرئيسية';
        icon = Icons.account_balance_outlined;
        total = _num(summary['cashboxBalance']);
        goldTotal = true;
      case _FinanceCardKind.todayExpenses:
        title = 'مصروفات اليوم';
        icon = Icons.account_balance_wallet_outlined;
        total = '${_num(summary['todayExpenses'])}−';
        goldTotal = true;
      case _FinanceCardKind.todayCollections:
        title = 'تحصيلات اليوم';
        icon = Icons.savings_outlined;
        total = summary['collectionsToday'] != null
            ? '${_num(summary['collectionsToday'])}+'
            : (todayIn != null ? '${_num(todayIn)}+' : '--');
        goldTotal = true;
    }

    // كل كروت الكاروسيل بنفس تصميم الخزينة الكحلي بحد ذهبي
    // (ملاحظة المالك) في الوضع الفاتح؛ والداكن كحلي أصلًا.
    final onNavy = !isDark;
    final cardText =
        onNavy ? AppColors.lightBackground : AppColors.classicText(isDark);
    final cardText2 =
        onNavy ? AppColors.goldLight : AppColors.classicText2(isDark);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: onNavy ? AppColors.navy : AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: onNavy
              ? AppColors.gold.withValues(alpha: 0.5)
              : AppColors.classicBorder(isDark),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // العنوان + شريحة التاريخ
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.goldLight),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: cardText,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: onNavy ? Colors.white.withValues(alpha: 0.1) : AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  dateChip,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: cardText2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // الإجمالي الكبير — في المنتصف
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  // الرقم الكبير بتدرّج الذهبي المعتمد (v2) عند الذهبي
                  child: goldTotal
                      ? ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: (rect) => LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: AppColors.classicGoldGradient(isDark),
                          ).createShader(rect),
                          child: Text(
                            total,
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              height: 1,
                              color: Colors.white,
                            ),
                          ),
                        )
                      : Text(
                          total,
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            height: 1,
                            color: AppColors.classicText(isDark),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  'ج.م',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cardText2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Center(
            child: Container(
              width: 36,
              height: 3,
              decoration: BoxDecoration(
                color: AppColors.classicGold(isDark),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const Spacer(),
          // تفاصيل كل بطاقة
          _buildDetails(isDark || onNavy, summary),
        ],
      ),
    );
  }

  Widget _buildDetails(bool isDark, Map<String, dynamic> summary) {
    switch (kind) {
      case _FinanceCardKind.mainCashbox:
        // يفضّل حقول الملخص إن وفّرها الـ API، وإلا ما جلبه منحنى الخزينة
        final inToday = summary['cashboxTodayIn'] ?? todayIn;
        final statDark = true;
        final outToday = summary['cashboxTodayOut'] ?? todayOut;
        return Row(
          children: [
            _MiniStat(
              label: 'وارد اليوم',
              value: inToday != null ? '${_num(inToday)}+' : '--',
              isDark: statDark,
              icon: Icons.arrow_downward_rounded,
              valueColor: AppColors.classicSuccess(true),
            ),
            const SizedBox(width: 8),
            _MiniStat(
              label: 'صادر اليوم',
              value: outToday != null ? '${_num(outToday)}-' : '--',
              isDark: statDark,
              icon: Icons.arrow_upward_rounded,
              valueColor: AppColors.classicError(true),
            ),
            const SizedBox(width: 8),
            _MiniStat(
              label: 'تحصيلات',
              value: summary['collectionsToday'] != null
                  ? '${_num(summary['collectionsToday'])}+'
                  : '--',
              isDark: statDark,
              icon: Icons.savings_outlined,
            ),
          ],
        );
      case _FinanceCardKind.todayExpenses:
        // أكبر بنود اليوم — تُعرض فقط إن وفّرها ملخص اللوحة
        final top = summary['todayExpensesTop'];
        final rows = top is List ? top.take(4).toList() : const [];
        if (rows.isEmpty) {
          return Text(
            'إجمالي مصروفات اليوم الحالي',
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.classicText2(isDark),
            ),
          );
        }
        return Column(
          children: [
            for (final row in rows)
              if (row is Map)
                _DetailRow(
                  label: '${row['name'] ?? row['label'] ?? ''}',
                  value: _num(row['amount'] ?? row['total']),
                  isDark: isDark,
                ),
          ],
        );
      case _FinanceCardKind.todayCollections:
        // نقدي / تحويل بنكي — تُعرض فقط إن وفّرهما ملخص اللوحة
        final cash = summary['collectionsTodayCash'];
        final bank = summary['collectionsTodayBank'];
        if (cash == null && bank == null) {
          return Text(
            'إجمالي تحصيلات اليوم الحالي',
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.classicText2(isDark),
            ),
          );
        }
        return Column(
          children: [
            _DetailRow(label: 'نقدي', value: _num(cash), isDark: isDark),
            _DetailRow(
              label: 'تحويل بنكي',
              value: _num(bank),
              isDark: isDark,
            ),
          ],
        );
    }
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final bool isDark;
  final IconData? icon;
  final Color? valueColor;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.isDark,
    this.icon,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 11, color: AppColors.classicText2(isDark)),
                  const SizedBox(width: 3),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.classicText2(isDark),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            // القيمة تصغر بدل القص حتى لا يختفي رقم عند خط كبير
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: valueColor ?? AppColors.classicText(isDark),
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isDark;

  const _DetailRow({
    required this.label,
    required this.value,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.classicText(isDark),
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.classicText(isDark),
            ),
          ),
        ],
      ),
    );
  }
}
