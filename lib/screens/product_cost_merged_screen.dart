import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../services/permission_service.dart';
import '../widgets/design_kit.dart';

/// الورقة المدمجة «المنتج بالكامل» — قراءة فقط.
///
/// مرآة درج التكلفة في بلازور (ProductForm، وضع «المنتج بالكامل»):
/// ورقة واحدة تجمع ورقة المنتج وأوراق مكوناته مضروبة في كمية كل
/// مكوّن، والنسب (غير مباشرة 15%، أرباح المصنع 5%، انحراف 2%)
/// تُحسب مرة واحدة على المجموع المدمج. لا ورقة منفصلة للمنتج وحده،
/// ولا سعر بيع في هذه الشاشة لأي دور — الخادم لا يرسله أصلًا،
/// والمبيعات لا تصل إلى المسار. التحرير يبقى من شاشة تعديل المنتج
/// (ورقة المنتج) ومن بلازور (أوراق المكونات).
///
/// اللغة البصرية لغة فرع design/tokens كما في شاشات التصنيع:
/// ترويسة كحلية #102139 بخط ذهبي شعري #C8A95E، خلفية كريمية،
/// وبطاقات منظمة واعية بالوضعين عبر مساعدات AppColors الكلاسيكية،
/// والخط من إعدادات التطبيق عبر ثيم النصوص.
class ProductCostMergedScreen extends StatefulWidget {
  final int productId;
  final String productName;

  /// باقة البداية من نوع تسعير المنتج إن وُجدت (CClass/Premium/Elite).
  final String? initialTier;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const ProductCostMergedScreen({
    super.key,
    required this.productId,
    required this.productName,
    this.initialTier,
    this.debugSnapshot,
  });

  @override
  State<ProductCostMergedScreen> createState() =>
      _ProductCostMergedScreenState();
}

class _ProductCostMergedScreenState extends State<ProductCostMergedScreen> {
  static const List<String> _tierKeys = ['CClass', 'Premium', 'Elite'];
  static const Map<String, String> _tierLabels = {
    'CClass': 'ستاندرد',
    'Premium': 'بريميوم',
    'Elite': 'إيليت',
  };

  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  String _tier = 'CClass';
  bool _tierTouched = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  /// أدوار التكلفة في بلازور (ShowCost): Admin وAccountManager
  /// والمحاسب والمصنع — نفس بوابة الخادم، دفاعًا ثانيًا في العميل.
  bool get _canSeeCost {
    final perm = PermissionService();
    return perm.canSeeFullProductPricing ||
        perm.canSeeCostOnlyProductPricing;
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialTier;
    if (initial != null && _tierKeys.contains(initial)) {
      _tier = initial;
    }
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _apply(snapshot);
      _loading = false;
    } else if (!_canSeeCost) {
      _loading = false;
      _error = 'ورقة التكلفة غير متاحة لهذا المستخدم';
    } else {
      _load();
    }
  }

  void _apply(Map<String, dynamic> data) {
    _data = data;
    // إن كانت باقة البداية فارغة وأخرى فيها بيانات، نبدأ من أول
    // باقة ذات بيانات حتى لا تُفتح الشاشة على فراغ مضلّل.
    if (!_tierTouched && !_tierHasData(_tier)) {
      for (final key in _tierKeys) {
        if (_tierHasData(key)) {
          _tier = key;
          break;
        }
      }
    }
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await http.get(
        Uri.parse(
            '$baseUrl/api/products/${widget.productId}/cost-sheet/merged'),
        headers: SessionService.instance.authHeaders,
      );
      if (!mounted) return;
      final body = jsonDecode(res.body);
      if (res.statusCode != 200 || body is! Map || body['data'] is! Map) {
        setState(() {
          _loading = false;
          _error = (body is Map && body['message'] != null)
              ? body['message'].toString()
              : 'فشل تحميل ورقة التكلفة';
        });
        return;
      }
      setState(() {
        _apply(Map<String, dynamic>.from(body['data'] as Map));
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'فشل تحميل ورقة التكلفة';
      });
    }
  }

  // ── تحليل دفاعي لاستجابة الخادم ──────────────────────────────

  double _num(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

  Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  List<Map<String, dynamic>> _list(dynamic value) => value is List
      ? value
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
      : <Map<String, dynamic>>[];

  String _str(dynamic value) {
    final text = (value ?? '').toString().trim();
    return text == 'null' ? '' : text;
  }

  Map<String, dynamic> get _tiers => _map(_data?['tiers']);

  Map<String, dynamic> _tierData(String key) => _map(_tiers[key]);

  bool _tierHasData(String key) => _tierData(key)['hasData'] == true;

  bool get _hasData => _data?['hasData'] == true;

  String get _productName {
    final fromServer = _str(_data?['productName']);
    return fromServer.isNotEmpty ? fromServer : widget.productName;
  }

  String _money(dynamic value) =>
      NumberFormat('#,##0.00', 'en_US').format(_num(value));

  String _quantity(dynamic value) {
    final n = _num(value);
    if (n == n.roundToDouble()) return n.toStringAsFixed(0);
    return n
        .toStringAsFixed(3)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  // ── البناء ───────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'رجوع',
          onPressed: () => Navigator.maybePop(context),
        ),
        backgroundColor: AppColors.navy,
        foregroundColor: AppColors.classicText(true),
        elevation: 0,
        centerTitle: true,
        // خط ذهبي شعري يختم الترويسة الكحلية كما في شاشات الفرع
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: AppColors.gold.withValues(alpha: 0.55),
          ),
        ),
        title: Text(
          'المنتج بالكامل',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.classicText(true),
              ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildError()
              : _buildBody(),
    );
  }

  Widget _buildError() {
    final isDark = _isDark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 44,
              color: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              _error ?? 'فشل تحميل ورقة التكلفة',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
            ),
            if (_canSeeCost) ...[
              const SizedBox(height: AppSpacing.lg),
              // الإجراء الذهبي الممتلئ الوحيد في الشاشة
              FilledButton(
                onPressed: _load,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  foregroundColor: AppColors.navy,
                  minimumSize: const Size(160, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                ),
                child: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    final tier = _tierData(_tier);
    final totals = _map(tier['totals']);
    final lines = _list(tier['lines']);
    final components = _list(_data?['components']);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xl),
      children: [
        _buildAnchor(totals),
        const SizedBox(height: AppSpacing.md),
        _buildTierSelector(),
        const SizedBox(height: AppSpacing.md),
        if (!_hasData)
          _buildEmpty()
        else ...[
          _buildLinesCard(lines, totals),
          const SizedBox(height: AppSpacing.md),
          _buildSummaryCard(tier, totals),
          if (components.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            _buildComponentsCard(components),
          ],
          const SizedBox(height: AppSpacing.md),
          Text(
            'عرض مدمج للقراءة فقط: كل بند هو مجموع البند نفسه من '
            'المنتج ومكوناته، والنسب حُسبت مرة واحدة على المجموع.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicHint(_isDark),
                  height: 1.6,
                ),
          ),
        ],
      ],
    );
  }

  /// مرساة الهوية: كحلي في الوضعين يختمه خط ذهبي شعري، وفي طرفها
  /// إجمالي الباقة المختارة.
  Widget _buildAnchor(Map<String, dynamic> totals) {
    final textTheme = Theme.of(context).textTheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: AppGradients.identityHeader,
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Icon(
                      Icons.calculate_outlined,
                      color: AppColors.gold,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _productName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleLarge?.copyWith(
                            color: AppColors.classicText(true),
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'تكلفة المنتج = ورقة المنتج + أوراق مكوناته معًا',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.goldLight,
                            fontSize: 12,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const StatusBadge(
                          label: 'للقراءة فقط',
                          color: AppColors.gold,
                          icon: Icons.visibility_outlined,
                          filled: true,
                          small: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'الإجمالي',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.goldLight,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _money(totals['total']),
                        style: textTheme.titleLarge?.copyWith(
                          color: AppColors.classicText(true),
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                      Text(
                        _tierLabels[_tier] ?? _tier,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.goldLight,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Container(
              height: 1,
              margin: const EdgeInsets.symmetric(horizontal: 20),
              color: AppColors.gold.withValues(alpha: 0.55),
            ),
          ],
        ),
      ),
    );
  }

  /// مبدّل الباقات الثلاث بإجمالي كل باقة — النشطة بطاقة بإطار ذهبي
  /// شعري، بلا ملء ذهبي، كما في مبدّلات الفرع.
  Widget _buildTierSelector() {
    final isDark = _isDark;
    final gold = AppColors.classicGold(isDark);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        children: [
          for (final key in _tierKeys)
            Expanded(
              child: Semantics(
                button: true,
                selected: _tier == key,
                label: _tierLabels[key],
                child: GestureDetector(
                  onTap: () => setState(() {
                    _tier = key;
                    _tierTouched = true;
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    constraints: const BoxConstraints(minHeight: 52),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 8),
                    decoration: BoxDecoration(
                      color: _tier == key
                          ? AppColors.classicCard(isDark)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      border: _tier == key
                          ? Border.all(color: gold.withValues(alpha: 0.55))
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _tierLabels[key] ?? key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelLarge?.copyWith(
                                    color: _tier == key
                                        ? gold
                                        : AppColors.classicText2(isDark),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _money(_map(_tierData(key)['totals'])['total']),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.classicHint(isDark),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    final isDark = _isDark;
    return _card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 40,
              color: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'لا توجد ورقة تكلفة محفوظة لهذا المنتج بعد',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'تُدخَل التكلفة من شاشة تعديل المنتج، وأوراق المكونات '
              'من نظام الويب، ثم تظهر هنا مدمجة.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  /// بطاقة منظمة بلغة الفرع: سطح البطاقة وحدّها الكلاسيكيان.
  Widget _card({required Widget child}) {
    final isDark = _isDark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: child,
    );
  }

  Widget _cardHeader({
    required IconData icon,
    required String title,
    String? trailing,
  }) {
    final isDark = _isDark;
    final gold = AppColors.classicGold(isDark);
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: gold.withValues(alpha: isDark ? 0.16 : 0.12),
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(icon, color: gold, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontWeight: FontWeight.w800,
                ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: gold,
                  fontWeight: FontWeight.w900,
                ),
          ),
      ],
    );
  }

  Widget _buildLinesCard(
      List<Map<String, dynamic>> lines, Map<String, dynamic> totals) {
    final isDark = _isDark;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeader(
            icon: Icons.list_alt_rounded,
            title: 'بنود التكلفة المباشرة',
            trailing: _money(totals['direct']),
          ),
          const SizedBox(height: AppSpacing.md),
          if (lines.isEmpty)
            Text(
              'لا توجد بنود مباشرة في هذه الباقة',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                  ),
            )
          else
            for (int i = 0; i < lines.length; i++) ...[
              if (i > 0)
                Divider(
                  height: AppSpacing.lg,
                  color: AppColors.classicBorder(isDark),
                ),
              _buildLineRow(lines[i]),
            ],
        ],
      ),
    );
  }

  Widget _buildLineRow(Map<String, dynamic> line) {
    final isDark = _isDark;
    final name = _str(line['name']);
    final statement = _str(line['statement']);
    final notes = _str(line['notes']);
    final quantity = _num(line['quantity']);
    final details = [
      if (statement.isNotEmpty) statement,
      if (notes.isNotEmpty) notes,
    ].join(' — ');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name.isEmpty ? 'بند بلا اسم' : name,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontWeight: FontWeight.w700,
                    ),
              ),
              if (details.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  details,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        height: 1.5,
                      ),
                ),
              ],
              if (quantity > 0) ...[
                const SizedBox(height: 6),
                StatusBadge(
                  label: 'الكمية ${_quantity(quantity)}',
                  color: AppColors.classicGold(isDark),
                  small: true,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Text(
          _money(line['amount']),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontWeight: FontWeight.w800,
              ),
        ),
      ],
    );
  }

  /// ملخص الحساب بترتيب شبكة بلازور نفسه وترقيمه.
  Widget _buildSummaryCard(
      Map<String, dynamic> tier, Map<String, dynamic> totals) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeader(
            icon: Icons.summarize_outlined,
            title: 'ملخص الحساب',
          ),
          const SizedBox(height: AppSpacing.md),
          _summaryRow('1. تكاليف مباشرة', totals['direct']),
          _summaryRow('2. تغليف', tier['packaging']),
          _summaryRow('3. نقل داخلي', tier['internalTransport']),
          _summaryRow(
            'الأساس',
            totals['base'],
            caption: 'مجموع البنود الثلاثة الأولى',
            emphasised: true,
          ),
          _summaryRow(
            '4. تكاليف صناعية غير مباشرة',
            totals['indirect'],
            caption: '15% من الأساس',
          ),
          _summaryRow(
            '5. أرباح المصنع',
            totals['profit'],
            caption: '5% من الأساس وغير المباشرة',
          ),
          _summaryRow(
            '6. انحراف معياري',
            totals['deviation'],
            caption: '2% من الأساس',
          ),
          _summaryRow('7. نقل وتسليم', tier['delivery']),
          const SizedBox(height: AppSpacing.md),
          // شريط الإجمالي الكحلي بنص ذهبي كما في شبكة بلازور
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.55),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'إجمالي تكلفة المنتج بالكامل',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: AppColors.goldLight,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                Text(
                  _money(totals['total']),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.goldLight,
                        fontWeight: FontWeight.w900,
                        fontSize: 19,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(
    String label,
    dynamic value, {
    String? caption,
    bool emphasised = false,
  }) {
    final isDark = _isDark;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontWeight:
                          emphasised ? FontWeight.w900 : FontWeight.w600,
                    ),
              ),
              if (caption != null) ...[
                const SizedBox(height: 1),
                Text(
                  caption,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.classicHint(isDark),
                        fontSize: 11,
                      ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Text(
          _money(value),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: emphasised
                    ? AppColors.classicGold(isDark)
                    : AppColors.classicText(isDark),
                fontWeight: FontWeight.w900,
              ),
        ),
      ],
    );
    if (!emphasised) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: row,
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 7),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: row,
    );
  }

  Widget _buildComponentsCard(List<Map<String, dynamic>> components) {
    final isDark = _isDark;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeader(
            icon: Icons.extension_outlined,
            title: 'المكونات الداخلة في الدمج',
          ),
          const SizedBox(height: 6),
          Text(
            'كل مكوّن دخل بمبالغه مضروبة في كميته.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  height: 1.6,
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (int i = 0; i < components.length; i++) ...[
            if (i > 0)
              Divider(
                height: AppSpacing.lg,
                color: AppColors.classicBorder(isDark),
              ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _str(components[i]['name']).isEmpty
                        ? 'مكوّن بلا اسم'
                        : _str(components[i]['name']),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                StatusBadge(
                  label: 'الكمية ×${_quantity(components[i]['quantity'])}',
                  color: AppColors.classicGold(isDark),
                  small: true,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
