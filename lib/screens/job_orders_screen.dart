import 'dart:async';
import '../widgets/app_snackbar.dart';
import 'dart:io';

import 'package:excel/excel.dart' as excel;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../widgets/app_states.dart';
import '../widgets/design_kit.dart';
import '../services/job_order_service.dart';
import '../services/theme_service.dart';
import 'invoice/invoice_details_screen.dart';
import 'job_order_details_screen.dart';

import '../widgets/app_drawer.dart';
/// «أوامر التشغيل» القديمة — قائمة تشغيل وتسليم فواتير البيع
/// والتوريد (/api/job-orders): حالات التسليم ومواعيده وتعديلها
/// وتصدير غير المسلّمة. ليست مكررة مع وحدة Job Order الجديدة
/// (/api/job-order: اعتماد أمر التنفيذ والعينة ومهندسه، ومركز
/// المراجعة، وورقة الطباعة) فبقيت بوظيفتها وأُعيد تصميمها بلغة
/// «طلب إذن» المرجع المعتمد 2026-12-28: شريط نافي بأيقونة ذهبية
/// وكبسولة، هيرو متدرج بقيمة ذهبية كبيرة وصندوق زجاجي وحبوب،
/// كروت بيضاء بكل البيانات، بلاطات نافي بحد ذهبي، مدخلات slate،
/// وخط الإعدادات بلا فرض أي عائلة خط.
class JobOrdersScreen extends StatefulWidget {
  final int userId;
  final String username;

  const JobOrdersScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<JobOrdersScreen> createState() => _JobOrdersScreenState();
}

class _JobOrdersScreenState extends State<JobOrdersScreen> {
  final JobOrderService _service = JobOrderService();
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  Map<String, dynamic> _stats = <String, dynamic>{};
  Map<String, dynamic> _capabilities = <String, dynamic>{};
  Map<String, dynamic> _company = <String, dynamic>{};
  bool _loading = true;
  bool _loadingMore = false;
  bool _exporting = false;
  String? _error;
  String _search = '';
  String _delivery = 'undelivered';
  String _type = 'all';
  String _due = 'all';
  DateTime? _dueFrom;
  DateTime? _dueTo;
  int _page = 1;
  bool _hasMore = false;
  Timer? _debounce;

  bool get _isDark => ThemeService().isDarkMode;
  Color get _textColor => AppColors.text(_isDark);
  Color get _secondaryTextColor => AppColors.textSecondary(_isDark);
  bool _can(String key) => _capabilities[key] == true;
  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;
  Color get _bgColor => _isDark ? AppPalette.navyInk : AppPalette.slate100;
  Color get _whiteCard => _isDark ? AppPalette.slate800 : Colors.white;

  String _arabicDate(dynamic value) {
    final date = value is DateTime
        ? value
        : DateTime.tryParse('${value ?? ''}')?.toLocal();
    if (date == null) return 'غير محدد';
    return '${DateFormat('d MMMM yyyy', 'ar').format(date)}'
        ' • ${DateFormat('EEEE', 'ar').format(date)}';
  }

  InputDecoration _slateInput(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontSize: 12),
      prefixIcon: Icon(icon, color: AppColors.goldDark, size: 19),
      filled: true,
      fillColor:
          _isDark ? Colors.white.withValues(alpha: 0.03) : AppPalette.slate50,
      border: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  int _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  double _num(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  Future<void> _load({bool append = false}) async {
    if (append) {
      if (!_hasMore || _loadingMore) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
        _page = 1;
      });
    }
    try {
      final data = await _service.getJobOrders(
        search: _search.trim().isEmpty ? null : _search.trim(),
        delivery: _delivery,
        type: _type,
        due: _due,
        dueFrom: _dueFrom,
        dueTo: _dueTo,
        page: append ? _page + 1 : 1,
      );
      final incoming = ((data['rows'] as List?) ?? const <dynamic>[])
          .map<Map<String, dynamic>>(_map)
          .toList();
      final pagination = _map(data['pagination']);
      if (!mounted) return;
      setState(() {
        if (append) {
          _rows.addAll(incoming);
          _page++;
        } else {
          _rows = incoming;
          _page = _int(pagination['page']).clamp(1, 999999);
        }
        _stats = _map(data['stats']);
        _capabilities = _map(data['capabilities']);
        _company = _map(data['company']);
        _hasMore = pagination['hasMore'] == true;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = error.toString();
      });
    }
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _search = value;
      _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_JobOrders'),
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          leading: const AppDrawerMenuButton(),
          title: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: AppRadius.all(AppRadius.xs),
                ),
                child: const Icon(
                  Icons.factory_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'أوامر التشغيل',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'تشغيل وتسليم فواتير البيع والتوريد',
                      style: TextStyle(fontSize: 11, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: <Widget>[
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: AppRadius.all(AppRadius.pill),
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${_int(_stats['UndeliveredCount'])} غير مسلّمة',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'تصدير وطباعة',
              enabled: !_exporting,
              icon: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.ios_share_rounded),
              onSelected: (String value) {
                if (value == 'excel') _exportExcel();
                if (value == 'pdf') _exportPdf();
              },
              itemBuilder: (_) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'excel',
                  child: Text(
                    'تصدير Excel بدون مبالغ',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'pdf',
                  child: Text(
                    'طباعة PDF بدون مبالغ',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
            IconButton(
              tooltip: 'تحديث',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: RefreshIndicator(
          color: AppColors.gold,
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.lg,
                    AppSpacing.lg,
                    0,
                  ),
                  child: Column(
                    children: <Widget>[
                      _hero(),
                      const SizedBox(height: AppSpacing.lg),
                      _controls(),
                    ],
                  ),
                ),
              ),
              ..._bodySlivers(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'أوامر غير مسلّمة الآن',
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_int(_stats['UndeliveredCount'])}',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                        height: 1.15,
                      ),
                    ),
                    const Text(
                      'الفواتير التي تحتاج تشغيل وتسليم مرتبة بأقرب موعد',
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: AppRadius.all(AppRadius.lg),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Column(
                  children: <Widget>[
                    Text(
                      '${_int(_stats['OverdueCount'])}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'متأخرة',
                      style: TextStyle(fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final pillWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: Icons.list_alt_rounded,
                      label: 'النتائج المطابقة',
                      value: '${_int(_stats['TotalCount'])} أمر',
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: Icons.tune_rounded,
                      label: 'بها بدائل مختارة',
                      value: '${_int(_stats['WithAlternativesCount'])} أمر',
                      highlighted: true,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _glassPill({
    required IconData icon,
    required String label,
    required String value,
    bool highlighted = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: highlighted
            ? AppColors.gold.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(
          color: highlighted
              ? AppColors.gold.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _controls() {
    return AppCard(
      color: _whiteCard,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'البحث والتصفية',
            icon: Icons.search_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (String value) {
                    setState(() {});
                    _onSearch(value);
                  },
                  style: TextStyle(color: _textColor, fontSize: 13),
                  decoration: _slateInput(
                    'بحث بالعميل أو الفاتورة أو الهاتف',
                    Icons.search_rounded,
                  ).copyWith(
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchController.clear();
                              _search = '';
                              _load();
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _openFilters,
                borderRadius: AppRadius.all(AppRadius.md),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: AppRadius.all(AppRadius.md),
                    border: Border.all(color: AppColors.gold, width: 1.4),
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: AppColors.gold,
                    size: 22,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: _tile(
                  label: 'غير مسلّمة',
                  icon: Icons.pending_actions_rounded,
                  selected: _delivery == 'undelivered',
                  onTap: () {
                    setState(() => _delivery = 'undelivered');
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _tile(
                  label: 'تم التسليم',
                  icon: Icons.check_circle_rounded,
                  selected: _delivery == 'delivered',
                  onTap: () {
                    setState(() => _delivery = 'delivered');
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _tile(
                  label: 'كل الحالات',
                  icon: Icons.apps_rounded,
                  selected: _delivery == 'all',
                  onTap: () {
                    setState(() => _delivery = 'all');
                    _load();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: _tile(
                  label: 'متأخرة',
                  icon: Icons.warning_amber_rounded,
                  selected: _due == 'overdue',
                  onTap: () {
                    setState(
                      () => _due = _due == 'overdue' ? 'all' : 'overdue',
                    );
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _tile(
                  label: 'اليوم',
                  icon: Icons.today_rounded,
                  selected: _due == 'today',
                  onTap: () {
                    setState(() => _due = _due == 'today' ? 'all' : 'today');
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _tile(
                  label: '7 أيام',
                  icon: Icons.date_range_rounded,
                  selected: _due == 'week',
                  onTap: () {
                    setState(() => _due = _due == 'week' ? 'all' : 'week');
                    _load();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// بلاطة اختيار بلغة المرجع: المختارة نافي بحد ذهبي.
  Widget _tile({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.navy
              : (_isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : AppPalette.slate50),
          borderRadius: AppRadius.all(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.divider(_isDark),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Column(
          children: <Widget>[
            Icon(icon, size: 20, color: AppColors.gold),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : _textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _bodySlivers() {
    if (_loading) {
      return const <Widget>[
        SliverFillRemaining(child: AppLoading()),
      ];
    }
    if (_error != null) {
      return <Widget>[
        SliverFillRemaining(child: AppError(message: _error!, onRetry: _load)),
      ];
    }
    if (_rows.isEmpty) {
      return <Widget>[
        SliverFillRemaining(
          child: AppEmpty(
            message: 'لا توجد أوامر تشغيل مطابقة',
            icon: Icons.factory_outlined,
            onRefresh: _load,
          ),
        ),
      ];
    }
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        sliver: SliverList.builder(
          itemCount: _rows.length + (_hasMore ? 1 : 0),
          itemBuilder: (BuildContext context, int index) {
            if (index == _rows.length) {
              return Center(
                child: OutlinedButton.icon(
                  onPressed: _loadingMore ? null : () => _load(append: true),
                  icon: _loadingMore
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.expand_more_rounded),
                  label: Text(
                    _loadingMore ? 'جاري التحميل...' : 'تحميل المزيد',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              );
            }
            return _card(_rows[index]);
          },
        ),
      ),
    ];
  }

  Widget _card(Map<String, dynamic> row) {
    final id = _int(row['TransactionID']);
    final delivered = row['IsDelivered'] == true || row['IsDelivered'] == 1;
    final purchase = '${row['TransactionType']}' == 'Purchase';
    final due = DateTime.tryParse('${row['DueDate'] ?? ''}');
    final overdue = !delivered &&
        due != null &&
        DateUtils.dateOnly(due.toLocal())
            .isBefore(DateUtils.dateOnly(DateTime.now()));
    final color = delivered
        ? AppColors.success
        : overdue
            ? AppColors.error
            : AppColors.warning;
    final responsible = '${row['EmpName'] ?? ''}'.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        color: _whiteCard,
        padding: const EdgeInsets.all(AppSpacing.lg),
        radius: AppRadius.xxl,
        onTap: () => _openDetails(id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: AppRadius.all(AppRadius.md),
                    border: Border.all(color: AppColors.gold, width: 1.4),
                  ),
                  child: Icon(
                    purchase
                        ? Icons.local_shipping_rounded
                        : Icons.factory_rounded,
                    color: AppColors.gold,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${row['ReferenceNumber'] ?? '#$id'}',
                        style: TextStyle(
                          color: _textColor,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        purchase ? 'أمر توريد' : 'أمر بيع',
                        style: TextStyle(
                          color: _secondaryTextColor,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge(
                  label: delivered
                      ? 'تم التسليم'
                      : overdue
                          ? 'متأخر'
                          : 'غير مسلّم',
                  color: color,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.16),
                    borderRadius: AppRadius.all(AppRadius.sm),
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    color: AppColors.goldDark,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${row['PartyName'] ?? ''}',
                        style: TextStyle(
                          color: _textColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if ('${row['Phone'] ?? ''}'.trim().isNotEmpty)
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            '${row['Phone']}',
                            style: TextStyle(
                              color: _secondaryTextColor,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_can('canSeeAmounts') && row['GrandTotal'] != null)
                  AmountText(
                    value: '${_money(row['GrandTotal'])} ج',
                    color: AppColors.goldDark,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            _infoGrid(<(String, String)>[
              ('موعد التسليم', _arabicDate(row['DueDate'])),
              ('تاريخ الفاتورة', _arabicDate(row['TransactionDate'])),
              ('عدد البنود', '${_int(row['ItemsCount'])} بند'),
              ('بدائل مختارة', '${_int(row['AlternativeItemsCount'])} بديل'),
              (
                'أقصى مدة تنفيذ',
                _int(row['MaxPeriodDays']) > 0
                    ? '${_int(row['MaxPeriodDays'])} يوم'
                    : 'غير محددة',
              ),
              (
                purchase ? 'العميل المرتبط' : 'الموظف',
                responsible.isEmpty ? '—' : responsible,
              ),
            ]),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openDetails(id),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.all(AppRadius.md),
                        side: const BorderSide(
                          color: AppColors.gold,
                          width: 1.4,
                        ),
                      ),
                    ),
                    icon: const Icon(
                      Icons.factory_rounded,
                      size: 18,
                      color: AppColors.gold,
                    ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        purchase ? 'أمر التوريد' : 'أمر التشغيل',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_can('canEditDueDate') && !delivered) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _editDueDate(row),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _textColor,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.all(AppRadius.md),
                        ),
                      ),
                      icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'الموعد',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (_can('canOpenInvoices')) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openInvoice(id, purchase),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _textColor,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.all(AppRadius.md),
                        ),
                      ),
                      icon: const Icon(Icons.receipt_long_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'الفاتورة',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// شبكة بيانات معنونة عمودين (عمود واحد عند خط كبير) — كل
  /// بيانات الصف ظاهرة ومنظمة بلا إخفاء.
  Widget _infoGrid(List<(String, String)> cells) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final cellWidth = _largeFont
            ? constraints.maxWidth
            : (constraints.maxWidth - AppSpacing.sm) / 2;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final cell in cells)
              SizedBox(
                width: cellWidth,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm + 2,
                  ),
                  decoration: BoxDecoration(
                    color: _isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : AppPalette.slate50,
                    borderRadius: AppRadius.all(AppRadius.md),
                    border: Border.all(color: AppColors.divider(_isDark)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        cell.$1,
                        style: TextStyle(
                          fontSize: 11,
                          color: _secondaryTextColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cell.$2,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _openFilters() async {
    String type = _type;
    DateTime? from = _dueFrom;
    DateTime? to = _dueTo;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) =>
              SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              decoration: BoxDecoration(
                color: _whiteCard,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'فلاتر أوامر التشغيل',
                    style: TextStyle(
                      color: _textColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    style: TextStyle(color: _textColor, fontSize: 13),
                    decoration: _slateInput(
                      'نوع الأمر',
                      Icons.factory_rounded,
                    ),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                          value: 'all', child: Text('كل الأنواع', style: TextStyle(fontSize: 12.5))),
                      DropdownMenuItem<String>(
                          value: 'sale', child: Text('أوامر بيع', style: TextStyle(fontSize: 12.5))),
                      DropdownMenuItem<String>(
                          value: 'purchase', child: Text('أوامر توريد', style: TextStyle(fontSize: 12.5))),
                    ],
                    onChanged: (String? value) {
                      if (value != null) setSheetState(() => type = value);
                    },
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    tileColor: _isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : AppPalette.slate50,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.all(AppRadius.md),
                      side: BorderSide(color: AppColors.divider(_isDark)),
                    ),
                    leading: const Icon(
                      Icons.calendar_month_rounded,
                      color: AppColors.goldDark,
                    ),
                    title: const Text(
                      'من تاريخ تسليم',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      _arabicDate(from),
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: from == null
                        ? null
                        : IconButton(
                            onPressed: () => setSheetState(() => from = null),
                            icon: const Icon(Icons.close_rounded),
                          ),
                    onTap: () async {
                      final date = await _pickDate(from);
                      if (date != null) setSheetState(() => from = date);
                    },
                  ),
                  ListTile(
                    tileColor: _isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : AppPalette.slate50,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.all(AppRadius.md),
                      side: BorderSide(color: AppColors.divider(_isDark)),
                    ),
                    leading: const Icon(
                      Icons.event_available_rounded,
                      color: AppColors.goldDark,
                    ),
                    title: const Text(
                      'إلى تاريخ تسليم',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      _arabicDate(to),
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: to == null
                        ? null
                        : IconButton(
                            onPressed: () => setSheetState(() => to = null),
                            icon: const Icon(Icons.close_rounded),
                          ),
                    onTap: () async {
                      final date = await _pickDate(to);
                      if (date != null) setSheetState(() => to = date);
                    },
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.navy,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.all(AppRadius.lg),
                        ),
                      ),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text(
                        'تطبيق الفلاتر',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (apply == true) {
      setState(() {
        _type = type;
        _dueFrom = from;
        _dueTo = to;
      });
      _load();
    }
  }

  Future<DateTime?> _pickDate(DateTime? initial) {
    return showDatePicker(
      context: context,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
  }

  Future<void> _editDueDate(Map<String, dynamic> row) async {
    // نافذة التعديل تفتح بالتاريخ الحقيقي (RealDueDate) لا المعروض المخفي،
    // كما في بلازور JobOrders.razor:1125 — حتى لا يُكتب تاريخ مخفي فوق الحقيقي.
    DateTime? due =
        DateTime.tryParse('${row['RealDueDate'] ?? row['DueDate'] ?? ''}')
            ?.toLocal();
    final notes = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setDialogState) =>
            AlertDialog(
          backgroundColor: _whiteCard,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.all(AppRadius.xxl),
          ),
          title: const Text(
            'تعديل تاريخ التسليم',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                tileColor: _isDark
                    ? Colors.white.withValues(alpha: 0.03)
                    : AppPalette.slate50,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.md),
                  side: BorderSide(color: AppColors.divider(_isDark)),
                ),
                leading: const Icon(
                  Icons.edit_calendar_rounded,
                  color: AppColors.goldDark,
                ),
                title: Text(
                  due == null ? 'اختر التاريخ' : _arabicDate(due),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onTap: () async {
                  final selected = await _pickDate(due);
                  if (selected != null) setDialogState(() => due = selected);
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: notes,
                maxLines: 3,
                style: TextStyle(color: _textColor, fontSize: 13),
                decoration: _slateInput(
                  'ملاحظات التعديل',
                  Icons.notes_rounded,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء', style: TextStyle(fontSize: 13)),
            ),
            FilledButton(
              onPressed:
                  due == null ? null : () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.lg),
                ),
              ),
              child: const Text(
                'حفظ',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      try {
        final result = await _service.updateDueDate(
          id: _int(row['TransactionID']),
          dueDate: due,
          notes: notes.text.trim(),
        );
        if (mounted) _message('${result['message'] ?? 'تم تعديل التاريخ'}');
        await _load();
      } catch (error) {
        if (mounted) _message(error.toString(), error: true);
      }
    }
    notes.dispose();
  }

  void _openDetails(int id) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => JobOrderDetailsScreen(
          userId: widget.userId,
          username: widget.username,
          transactionId: id,
        ),
      ),
    ).then((_) => _load());
  }

  void _openInvoice(int id, bool purchase) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => InvoiceDetailsScreen(
          transactionId: id,
          username: widget.username,
          invoiceType: purchase ? 'Purchase' : 'Sale',
        ),
      ),
    );
  }

  String _money(dynamic value) {
    return NumberFormat('#,##0.##', 'en_US').format(_num(value));
  }

  List<Map<String, dynamic>> get _undeliveredRows => _rows
      .where((row) => !(row['IsDelivered'] == true || row['IsDelivered'] == 1))
      .toList();

  Future<void> _exportExcel() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final workbook = excel.Excel.createExcel();
      final sheet = workbook['أوامر التشغيل غير المسلمة'];
      sheet.appendRow(<excel.CellValue>[
        excel.TextCellValue('#'),
        excel.TextCellValue('النوع'),
        excel.TextCellValue('رقم الفاتورة'),
        excel.TextCellValue('العميل'),
        excel.TextCellValue('الموظف'),
        excel.TextCellValue('التليفون'),
        excel.TextCellValue('تاريخ الفاتورة'),
        excel.TextCellValue('التسليم المتوقع'),
        excel.TextCellValue('عدد البنود'),
        excel.TextCellValue('بدائل مختارة'),
      ]);
      for (var index = 0; index < _undeliveredRows.length; index++) {
        final row = _undeliveredRows[index];
        sheet.appendRow(<excel.CellValue>[
          excel.IntCellValue(index + 1),
          excel.TextCellValue(
              '${row['TransactionType']}' == 'Purchase' ? 'توريد' : 'بيع'),
          excel.TextCellValue('${row['ReferenceNumber'] ?? ''}'),
          excel.TextCellValue('${row['PartyName'] ?? ''}'),
          excel.TextCellValue('${row['EmpName'] ?? ''}'),
          excel.TextCellValue('${row['Phone'] ?? ''}'),
          excel.TextCellValue('${row['TransactionDate'] ?? ''}'),
          excel.TextCellValue('${row['DueDate'] ?? ''}'),
          excel.IntCellValue(_int(row['ItemsCount'])),
          excel.IntCellValue(_int(row['AlternativeItemsCount'])),
        ]);
      }
      final bytes = workbook.save();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final directory = await getApplicationDocumentsDirectory();
      final file = File(
          '${directory.path}/JobOrders_Undelivered_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.xlsx');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile(file.path,
                mimeType:
                    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
          ],
          text: 'أوامر التشغيل غير المسلّمة',
        ),
      );
    } catch (error) {
      if (mounted) _message('تعذر التصدير: $error', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final regularData =
          await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
      final logoData = await rootBundle.load('assets/images/logo.png');
      final regular = pw.Font.ttf(regularData);
      final bold = pw.Font.ttf(boldData);
      final logo = pw.MemoryImage(logoData.buffer.asUint8List());
      final document = pw.Document();
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(24),
          textDirection: pw.TextDirection.rtl,
          theme: pw.ThemeData.withFont(base: regular, bold: bold),
          header: (_) => pw.Column(
            children: <pw.Widget>[
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  pw.Row(
                    children: <pw.Widget>[
                      pw.Image(logo, width: 45, height: 45),
                      pw.SizedBox(width: 8),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: <pw.Widget>[
                          pw.Text(
                            '${_company['CompanyName'] ?? 'COCOBOLO'}',
                            style: pw.TextStyle(font: bold, fontSize: 14),
                          ),
                          pw.Text(
                            '${_company['Address'] ?? ''} ${_company['Phone1'] ?? ''}',
                            style: pw.TextStyle(font: regular, fontSize: 7),
                          ),
                        ],
                      ),
                    ],
                  ),
                  pw.Column(
                    children: <pw.Widget>[
                      pw.Text(
                        'أوامر التشغيل غير المسلّمة',
                        style: pw.TextStyle(
                          font: bold,
                          fontSize: 18,
                          color: const PdfColor.fromInt(0xFF1E3A8A),
                        ),
                      ),
                      pw.Text(
                        'تقرير تشغيلي — بدون مبالغ مالية',
                        style: pw.TextStyle(font: regular, fontSize: 8),
                      ),
                    ],
                  ),
                  pw.Text(
                    DateFormat('yyyy/MM/dd HH:mm').format(DateTime.now()),
                    style: pw.TextStyle(font: regular, fontSize: 8),
                  ),
                ],
              ),
              pw.Divider(
                  color: const PdfColor.fromInt(0xFF0F172A), thickness: 1.5),
            ],
          ),
          build: (_) => <pw.Widget>[
            pw.TableHelper.fromTextArray(
              headers: <String>[
                '#',
                'النوع',
                'رقم الفاتورة',
                'العميل',
                'الموظف',
                'التليفون',
                'تاريخ الفاتورة',
                'التسليم المتوقع',
                'البنود',
                'البدائل',
              ],
              data: _undeliveredRows.asMap().entries.map<List<String>>((entry) {
                final row = entry.value;
                return <String>[
                  '${entry.key + 1}',
                  '${row['TransactionType']}' == 'Purchase' ? 'توريد' : 'بيع',
                  '${row['ReferenceNumber'] ?? ''}',
                  '${row['PartyName'] ?? ''}',
                  '${row['EmpName'] ?? '—'}',
                  '${row['Phone'] ?? '—'}',
                  _date(row['TransactionDate']),
                  _date(row['DueDate']),
                  '${_int(row['ItemsCount'])}',
                  '${_int(row['AlternativeItemsCount'])}',
                ];
              }).toList(),
              headerStyle:
                  pw.TextStyle(font: bold, fontSize: 7, color: PdfColors.white),
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0F172A)),
              cellStyle: pw.TextStyle(font: regular, fontSize: 6.5),
              cellAlignment: pw.Alignment.centerRight,
            ),
          ],
          footer: (_) => pw.Center(
            child: pw.Text(
              'يعرض التقرير أوامر التشغيل غير المسلّمة فقط ولا يتضمن مبالغ مالية.',
              style: pw.TextStyle(
                  font: regular, fontSize: 7, color: PdfColors.grey600),
            ),
          ),
        ),
      );
      final directory = await getApplicationDocumentsDirectory();
      final file = File(
          '${directory.path}/JobOrders_Undelivered_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.pdf');
      await file.writeAsBytes(await document.save(), flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: 'application/pdf')],
          text: 'أوامر التشغيل غير المسلّمة',
        ),
      );
    } catch (error) {
      if (mounted) _message('تعذر إنشاء PDF: $error', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    return date == null ? '—' : DateFormat('yyyy/MM/dd').format(date.toLocal());
  }

  void _message(String text, {bool error = false}) {
    AppSnackbar.show(context, text, type: AppSnackbar.typeFor(error ? AppColors.error : AppColors.success), backgroundColor: error ? AppColors.error : AppColors.success);
  }
}
