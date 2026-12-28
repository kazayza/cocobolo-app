import 'dart:io';

import 'package:excel/excel.dart' as excel;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/factory_reports_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../maintenance/maintenance_orders_screen.dart';
import '../invoice/invoice_details_screen.dart';
import 'manufacturing_common.dart';
import 'plan_detail_screen.dart';
import 'stage_follow_screen.dart';

/// مركز تقارير المصنع — لوحة مدير المصنع وتقاريره كما في
/// بلازور: كل رقم يفتح تقريره مفلترًا، وكل تقرير بفلاتره
/// وتصديره وطباعته. البوابات وحجب المبالغ على الخادم؛ ما لا
/// يملكه المستخدم لا يصل الشاشة أصلًا، والتصدير والطباعة من
/// نفس البيانات المحجوبة التي وصلت. تفاصيل الجزاء المنظمة
/// تصل أصحابها فقط (detail من الخادم، وnull لغيرهم) وتُعرض
/// في ورقة سفلية بكل حقولها.
///
/// التصميم بلغة شاشة «طلب إذن» المرجع المعتمد: شريط نافي
/// بأيقونة ذهبية وكبسولة ذهبية، هيرو متدرج بقيمة ذهبية كبيرة
/// وصندوق زجاجي وحبوب زجاجية، كروت بيضاء بأقسام، وشريط سفلي
/// أبيض بزر ذهبي. خط الإعدادات ومقياسه محترمان بلا عائلة
/// خط مفروضة.
class FactoryReportsScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const FactoryReportsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<FactoryReportsScreen> createState() => _FactoryReportsScreenState();
}

class _FactoryReportsScreenState extends State<FactoryReportsScreen> {
  final FactoryReportsService _service = FactoryReportsService();
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final GlobalKey _detailKey = GlobalKey();

  Map<String, dynamic>? _center;
  bool _loading = true;
  String? _error;
  bool _exporting = false;

  String _preset = 'month';
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _to = DateTime.now();
  String? _selectedKey;
  String? _dept;
  String? _responsible;
  String? _status;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  List<Map<String, dynamic>> get _reports => mList(_center?['reports']);

  Map<String, dynamic>? get _selected {
    for (final report in _reports) {
      if (mStr(report['key']) == _selectedKey) return report;
    }
    return _reports.isEmpty ? null : _reports.first;
  }

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _center = mMap(snapshot['center']);
      _preset = mStr(snapshot['preset'], 'month');
      _from = mDateTime(snapshot['from']) ?? _from;
      _to = mDateTime(snapshot['to']) ?? _to;
      _selectedKey = mStr(snapshot['selectedKey']).isEmpty
          ? null
          : mStr(snapshot['selectedKey']);
      _status = mStr(snapshot['status']).isEmpty
          ? null
          : mStr(snapshot['status']);
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool scrollToDetail = false}) async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final center = await _service.getCenter(
        from: mApiDate(_from),
        to: mApiDate(_to),
        dept: _dept,
        responsible: _responsible,
        status: _status,
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _center = center;
        _loading = false;
        if (_selectedKey != null &&
            !_reports.any((r) => mStr(r['key']) == _selectedKey)) {
          _selectedKey = null;
        }
      });
      if (scrollToDetail) _scrollToDetail();
    } catch (e) {
      if (!mounted) return;
      if (_center != null) {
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

  void _scrollToDetail() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _detailKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 350),
          alignment: 0.02,
        );
      }
    });
  }

  void _applyPreset(String preset) {
    final now = DateTime.now();
    setState(() {
      _preset = preset;
      switch (preset) {
        case 'today':
          _from = DateTime(now.year, now.month, now.day);
          _to = now;
        case 'week':
          _from = now.subtract(const Duration(days: 6));
          _to = now;
        case 'month':
          _from = DateTime(now.year, now.month, 1);
          _to = now;
      }
    });
    if (preset != 'custom') _load();
  }

  /// فتح تقرير من بطاقة: يمسح فلاتر التقرير كما في بلازور.
  void _openReport(String key) {
    setState(() {
      _selectedKey = key;
      _dept = null;
      _responsible = null;
      _status = null;
      _search.clear();
    });
    _load(scrollToDetail: true);
  }

  /// فتح تقرير من مؤشر أو قرار: حالة مضبوطة والفترة كما هي.
  void _openReportFiltered(String key, String? status) {
    setState(() {
      _selectedKey = key;
      _status = status;
      _dept = null;
      _responsible = null;
      _search.clear();
    });
    _load(scrollToDetail: true);
  }

  void _clearFilters() {
    setState(() {
      _dept = null;
      _responsible = null;
      _status = null;
      _search.clear();
    });
    _load();
  }

  Future<void> _openLink(Map<String, dynamic> link) async {
    final kind = mStr(link['kind']);
    final planId = mInt(link['planId']);
    switch (kind) {
      case 'plan':
      case 'maintenancePlan':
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
      case 'stageFollow':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StageFollowScreen(
              userId: widget.userId,
              username: widget.username,
            ),
          ),
        );
      case 'maintenance':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MaintenanceOrdersScreen(
              userId: widget.userId,
              username: widget.username,
            ),
          ),
        );
      case 'invoice':
        final transactionId = mInt(link['transactionId']);
        if (transactionId <= 0) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => InvoiceDetailsScreen(
              transactionId: transactionId,
              username: widget.username,
            ),
          ),
        );
      case 'materialStock':
      case 'materialIssues':
        mSnack(context, 'شاشة خامات المصنع غير متاحة بعد في التطبيق');
      default:
        break;
    }
    if (mounted && !_isDebug) _load();
  }

  // ═══ تصدير وطباعة من نفس DTO المحجوب ═══

  List<String> _cellsOf(Map<String, dynamic> row) =>
      (row['cells'] is List ? row['cells'] as List : const [])
          .map((c) => mStr(c, '—'))
          .toList();

  List<String> _columnsOf(Map<String, dynamic> report) =>
      (report['columns'] is List ? report['columns'] as List : const [])
          .map((c) => mStr(c))
          .toList();

  Future<void> _exportExcel(Map<String, dynamic> report) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final book = excel.Excel.createExcel();
      final title = mStr(report['title'], 'تقرير المصنع');
      final sheetName = title.length > 31 ? title.substring(0, 31) : title;
      final sheet = book[sheetName];
      sheet.appendRow([excel.TextCellValue(title)]);
      sheet.appendRow([
        excel.TextCellValue(
          'الفترة ${mDate(mApiDate(_from))} — ${mDate(mApiDate(_to))}'
          ' · ${mStr(report['indicator'])}',
        ),
      ]);
      sheet.appendRow(
        _columnsOf(report).map(excel.TextCellValue.new).toList(),
      );
      for (final row in mList(report['rows'])) {
        sheet.appendRow(_cellsOf(row).map(excel.TextCellValue.new).toList());
      }
      final bytes = book.save();
      if (bytes == null) throw Exception('تعذر إنشاء ملف التصدير');
      final dir = await getTemporaryDirectory();
      final stamp = mApiDate(DateTime.now()).replaceAll('-', '');
      final file = File('${dir.path}/تقرير-$title-$stamp.xlsx');
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              file.path,
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          text: title,
        ),
      );
    } catch (e) {
      if (mounted) mSnack(context, 'تعذر تصدير التقرير: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _printReport(Map<String, dynamic> report) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final regularData =
          await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
      final regular = pw.Font.ttf(regularData);
      final bold = pw.Font.ttf(boldData);
      final title = mStr(report['title'], 'تقرير المصنع');
      final columns = _columnsOf(report);
      final rows = mList(report['rows']).map(_cellsOf).toList();
      final doc = pw.Document();
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape,
          textDirection: pw.TextDirection.rtl,
          theme: pw.ThemeData.withFont(base: regular, bold: bold),
          build: (_) => [
            pw.Text(
              title,
              style: pw.TextStyle(font: bold, fontSize: 17),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'الفترة ${mDate(mApiDate(_from))} — ${mDate(mApiDate(_to))}'
              ' · ${mStr(report['indicator'])}',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              headers: columns,
              data: rows,
              headerStyle: pw.TextStyle(font: bold, fontSize: 8.5),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellAlignment: pw.Alignment.centerRight,
              headerAlignment: pw.Alignment.centerRight,
            ),
          ],
        ),
      );
      await Printing.layoutPdf(onLayout: (_) => doc.save(), name: title);
    } catch (e) {
      if (mounted) mSnack(context, 'تعذر طباعة التقرير: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ═══ البناء ═══

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final selected = _selected;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: FormNames.factoryReports),
        backgroundColor: isDark ? AppPalette.navyInk : AppPalette.slate100,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: AppRadius.all(AppRadius.xs),
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مركز تقارير المصنع',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'تشغيل وصيانة وجزاءات',
                      style: TextStyle(fontSize: 11, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث',
              onPressed: _loading ? null : _load,
            ),
            Container(
              margin: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm + 2,
                horizontal: AppSpacing.md,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: AppRadius.all(AppRadius.pill),
              ),
              alignment: Alignment.center,
              child: Text(
                '${_reports.length} تقرير',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: selected == null
            ? null
            : _buildStickyBottomBar(selected),
        body: _loading && _center == null
            ? const AppLoading(message: 'جارٍ تحميل مركز تقارير المصنع…')
            : _error != null && _center == null
                ? AppError(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    color: AppColors.gold,
                    onRefresh: _load,
                    child: ListView(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.xxl,
                      ),
                      children: _content(context),
                    ),
                  ),
      ),
    );
  }

  /// الشريط السفلي الأبيض بلغة طلب إذن: تصدير التقرير المختار
  /// وطباعته من نفس DTO المحجوب الذي وصل الشاشة.
  Widget _buildStickyBottomBar(Map<String, dynamic> report) {
    final isDark = _isDark;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.slate800 : Colors.white,
        border: Border(
          top: BorderSide(color: AppColors.divider(isDark)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: _responsivePair(
          context,
          MActionButton(
            label: 'تصدير Excel',
            icon: Icons.table_view_rounded,
            color: AppColors.classicSuccess(isDark),
            busy: _exporting,
            onTap: () => _exportExcel(report),
          ),
          MActionButton(
            label: 'طباعة التقرير',
            icon: Icons.print_rounded,
            color: AppColors.classicGold(isDark),
            busy: _exporting,
            onTap: () => _printReport(report),
          ),
        ),
      ),
    );
  }

  /// هيرو طلب إذن: قيمة ذهبية كبيرة (خطط متأخرة إن وُجدت لوحة،
  /// وإلا عدد التقارير المتاحة) وصندوق زجاجي وحبوب زجاجية
  /// للفترة والبوابات التي منحها الخادم لهذا المستخدم.
  Widget _buildHero(BuildContext context, Map<String, dynamic> center) {
    final showDashboard = mBool(center['showDashboard']);
    final gates = mMap(center['gates']);
    final gateLabels = <String>[
      if (mBool(gates['operational'])) 'تشغيلي',
      if (mBool(gates['maintenance'])) 'صيانة',
      if (mBool(gates['maintenanceCost'])) 'تكلفة الصيانة',
      if (mBool(gates['penaltyDetail'])) 'تفاصيل الجزاءات',
    ];
    final largeFont = MediaQuery.textScalerOf(context).scale(10) > 12;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      showDashboard
                          ? 'خطط متأخرة عن التسليم'
                          : 'تقارير متاحة لصلاحيتك',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      showDashboard
                          ? '${mInt(center['latePlans'])}'
                          : '${_reports.length}',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      _selected == null
                          ? 'لوحة مدير المصنع وتقاريره'
                          : 'المختار: ${mStr(_selected!['title'])}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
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
                  children: [
                    Text(
                      '${_reports.length}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'تقرير',
                      style: TextStyle(fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final pillWidth = largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: Icons.calendar_month_rounded,
                      label: 'الفترة',
                      value:
                          '${mDate(mApiDate(_from))} — ${mDate(mApiDate(_to))}',
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: Icons.shield_rounded,
                      label: 'بواباتك من الخادم',
                      value: gateLabels.isEmpty
                          ? 'حسب صلاحية الشاشة'
                          : gateLabels.join(' · '),
                      isHighlighted: true,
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
    bool isHighlighted = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: isHighlighted
            ? AppColors.gold.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(
          color: isHighlighted
              ? AppColors.gold.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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

  List<Widget> _content(BuildContext context) {
    final isDark = _isDark;
    final center = _center ?? const <String, dynamic>{};
    final showDashboard = mBool(center['showDashboard']);
    return [
      _buildHero(context, center),
      const SizedBox(height: AppSpacing.lg),
      _periodCard(context),
      if (_loading) ...[
        const SizedBox(height: 10),
        LinearProgressIndicator(color: AppColors.classicGold(isDark)),
      ],
      if (showDashboard) ...[
        const SizedBox(height: 16),
        _sectionHead(context, 'لوحة مدير المصنع', Icons.dashboard_rounded),
        const SizedBox(height: 10),
        _kpiGrid(context, center),
        const SizedBox(height: 12),
        _pulseCard(context, center),
        const SizedBox(height: 12),
        _heatCard(context, center),
        const SizedBox(height: 12),
        _ganttCard(context, center),
        const SizedBox(height: 12),
        _decisionsCard(context, center),
      ],
      const SizedBox(height: 16),
      _sectionHead(
        context,
        _reports.length >= 7 ? 'التقارير السبعة' : 'التقارير المتاحة',
        Icons.assessment_rounded,
        trailing: '${_reports.length} تقرير',
      ),
      const SizedBox(height: 10),
      if (_reports.isEmpty)
        const AppEmpty(
          message: 'لا تقارير متاحة لصلاحيتك',
          hint: 'مركز تقارير المصنع ببوابات الأدوار وصلاحية الشاشة',
          icon: Icons.lock_rounded,
        )
      else
        for (final report in _reports) ...[
          _reportCard(context, report),
          const SizedBox(height: 10),
        ],
      _permissionsCard(context),
      if (_selected != null) ...[
        const SizedBox(height: 16),
        _detailCard(context, _selected!),
      ],
    ];
  }

  Widget _sectionHead(
    BuildContext context,
    String title,
    IconData icon, {
    String? trailing,
  }) {
    return AppSectionHeader(
      title: title,
      icon: icon,
      trailing: trailing == null || trailing.isEmpty
          ? null
          : Flexible(
              child: Text(
                trailing,
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary(_isDark),
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
              ),
            ),
    );
  }

  /// كارت طلب إذن الأبيض (slate800 ليلًا) بزوايا xxl.
  Widget _card(BuildContext context, Widget child) {
    return AppCard(
      color: _isDark ? AppPalette.slate800 : Colors.white,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: child,
    );
  }

  /// كحلي مقروء فوق بطاقة الوضعين: كحلي الهوية نهارًا ودرجته
  /// الفاتحة ليلًا (الكحلي الصرف يختفي فوق بطاقة الليل).
  Color get _navyAccent =>
      _isDark ? AppColors.infoLight : AppColors.navyLight;

  double _textScale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) / 14;

  /// زوج عناصر متجاوب: جنبًا إلى جنب متى اتسع العرض، ومكدّسًا
  /// بعرض كامل عند خط الإعدادات الكبير حتى لا يُقصّ أي نص.
  /// الارتفاع دائمًا طبيعي من المحتوى — لا ارتفاع ثابت.
  Widget _responsivePair(
    BuildContext context,
    Widget first,
    Widget second,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 340 || _textScale(context) > 1.3) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 10), second],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 10),
            Expanded(child: second),
          ],
        );
      },
    );
  }

  Widget _periodCard(BuildContext context) {
    return _card(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHead(context, 'فترة التقارير', Icons.calendar_month_rounded),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in const [
                ('today', 'اليوم', Icons.today_rounded),
                ('week', 'هذا الأسبوع', Icons.date_range_rounded),
                ('month', 'هذا الشهر', Icons.calendar_month_rounded),
                ('custom', 'فترة مخصصة', Icons.tune_rounded),
              ])
                MChip(
                  label: option.$2,
                  icon: option.$3,
                  active: _preset == option.$1,
                  onTap: () => _applyPreset(option.$1),
                ),
            ],
          ),
          if (_preset == 'custom') ...[
            const SizedBox(height: 12),
            _responsivePair(
              context,
              MDateField(
                label: 'من تاريخ',
                value: _from,
                onChanged: (d) {
                  if (d != null) setState(() => _from = d);
                },
              ),
              MDateField(
                label: 'إلى تاريخ',
                value: _to,
                onChanged: (d) {
                  if (d != null) setState(() => _to = d);
                },
              ),
            ),
            const SizedBox(height: 10),
            MActionButton(
              label: 'تطبيق الفترة',
              icon: Icons.check_rounded,
              color: AppColors.classicGold(_isDark),
              onTap: _load,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'الفترة: ${mDate(mApiDate(_from))} — ${mDate(mApiDate(_to))}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(_isDark),
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }

  Color _toneColor(String tone) {
    final isDark = _isDark;
    return switch (tone) {
      'red' => AppColors.classicError(isDark),
      'warn' || 'orange' => AppColors.classicWarning(isDark),
      // هوية الشاشة كحلي/عاجي/ذهبي محدود: درجات الخادم
      // الفيروزية والبنفسجية تُقرأ كحليًا وذهبيًا، والحالات
      // الدلالية (أحمر/تحذير) تبقى كما هي.
      'teal' => _navyAccent,
      'purple' => AppColors.classicGold(isDark),
      'navy' => _navyAccent,
      'gold' => AppColors.classicGold(isDark),
      _ => AppColors.classicGold(isDark),
    };
  }

  Widget _kpiGrid(BuildContext context, Map<String, dynamic> center) {
    final tiles =
        <(String, int, Map<String, dynamic>, IconData, Color, String, String?)>[
      (
        'خطط متأخرة عن التسليم',
        mInt(center['latePlans']),
        mMap(center['lateKpi']),
        Icons.schedule_rounded,
        AppColors.classicError(_isDark),
        'delays',
        'متأخر',
      ),
      (
        'بانتظار اعتماد',
        mInt(center['pendingApprovals']),
        mMap(center['pendingKpi']),
        Icons.hourglass_top_rounded,
        AppColors.classicWarning(_isDark),
        'stages',
        'بانتظار الاعتماد',
      ),
      (
        'تسليمات هذا الأسبوع',
        mInt(center['deliveriesThisWeek']),
        mMap(center['deliveriesKpi']),
        Icons.local_shipping_rounded,
        AppColors.classicGold(_isDark),
        'delays',
        'يستحق خلال أسبوع',
      ),
      (
        'عينات متأخرة',
        mInt(center['lateSamples']),
        mMap(center['samplesKpi']),
        Icons.science_rounded,
        _navyAccent,
        'samples',
        null,
      ),
    ];
    // إصلاح جذري لفيضان البطاقات العلوية: لا شبكة بارتفاع أو
    // نسبة ثابتة إطلاقًا. كل صف يأخذ ارتفاع أطول بطاقة فيه
    // بمحتواها الطبيعي عند مقياس خط الإعدادات مهما كبر،
    // وبطاقتا الصف متساويتان دائمًا، والنصوص تلتف ولا تُقصّ.
    // الأعمدة من العرض المتاح فقط: عمودان على الهاتف، وأربعة
    // على العرض الواسع، وعمود واحد على العرض الضيق جدًا.
    // تنبيه بنيوي: IntrinsicHeight هنا آمن لأن البطاقة نفسها
    // بلا أي LayoutBuilder داخلها فارتفاعها الذاتي هو ارتفاع
    // محتواها الحقيقي؛ لا تُدخل LayoutBuilder داخل البطاقة
    // وإلا انهار الصف كما حدث سابقًا في شاشات أخرى. وبديل
    // الجدول بخلايا fill مرفوض: كل الخلايا fill تنهار لصفر.
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 620
            ? 4
            : constraints.maxWidth >= 280
                ? 2
                : 1;
        final rows = (tiles.length / columns).ceil();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var row = 0; row < rows; row++) ...[
              if (row > 0) const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var col = 0; col < columns; col++) ...[
                      if (col > 0) const SizedBox(width: 10),
                      Expanded(
                        child: row * columns + col < tiles.length
                            ? _kpiTile(
                                context,
                                label: tiles[row * columns + col].$1,
                                count: tiles[row * columns + col].$2,
                                kpi: tiles[row * columns + col].$3,
                                icon: tiles[row * columns + col].$4,
                                color: tiles[row * columns + col].$5,
                                onTap: () => _openReportFiltered(
                                  tiles[row * columns + col].$6,
                                  tiles[row * columns + col].$7,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _kpiTile(
    BuildContext context, {
    required String label,
    required int count,
    required Map<String, dynamic> kpi,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = _isDark;
    final textTheme = Theme.of(context).textTheme;
    final chip = mStr(kpi['chip']);
    final sub = mStr(kpi['sub']);
    final spark = (kpi['spark'] is List ? kpi['spark'] as List : const [])
        .map(mInt)
        .toList();
    final maxSpark = spark.fold<int>(0, (a, b) => a > b ? a : b);
    return Semantics(
      button: true,
      label: '$label: $count',
      child: Material(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: color.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Icon(icon, size: 18, color: color),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        style: textTheme.labelLarge?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_left_rounded,
                      size: 18,
                      color: AppColors.classicHint(isDark),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // الرقم الكبير والشارة يلتفّان على سطرين عند الحاجة
                // بدل تصغيرهما أو قصّهما داخل صف ضيق.
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '$count',
                      style: textTheme.headlineMedium?.copyWith(
                        color: isDark
                            ? AppColors.classicText(true)
                            : AppColors.navy,
                        fontWeight: FontWeight.w900,
                        fontSize: 30,
                        height: 1.05,
                      ),
                    ),
                    if (chip.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: color.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          chip,
                          style: textTheme.labelSmall?.copyWith(
                            color: color,
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                  ],
                ),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    sub,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.classicText2(isDark),
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
                // فاصل مرن يثبّت الشريط المصغر أسفل البطاقة؛ ارتفاع
                // الصف نفسه من أطول محتوى طبيعي، فلا فيضان مهما
                // التفّت النصوص عند خط الإعدادات الكبير.
                const SizedBox(height: 12),
                const Spacer(),
                SizedBox(
                  height: 26,
                  child: spark.isEmpty
                      ? Align(
                          alignment: AlignmentDirectional.bottomStart,
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final value in spark)
                              Expanded(
                                child: Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                  ),
                                  height: maxSpark == 0
                                      ? 3
                                      : 3 + (value / maxSpark) * 23,
                                  decoration: BoxDecoration(
                                    color: color.withValues(
                                      alpha: value == 0 ? 0.25 : 0.85,
                                    ),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pulseCard(BuildContext context, Map<String, dynamic> center) {
    final isDark = _isDark;
    final pulse = mList(center['pulse']);
    final maxValue = pulse.fold<int>(
      0,
      (a, p) => [a, mInt(p['started']), mInt(p['completed'])]
          .reduce((x, y) => x > y ? x : y),
    );
    return _card(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHead(context, 'نبض الإنتاج — آخر 14 يومًا', Icons.monitor_heart_rounded),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _legendDot(context, _navyAccent, 'بدأت'),
              _legendDot(context, AppColors.classicGold(isDark), 'اكتملت'),
            ],
          ),
          const SizedBox(height: 12),
          if (maxValue == 0)
            Text(
              'لا مراحل بدأت أو اكتملت في آخر 14 يومًا.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                  ),
            )
          else
            // لا ارتفاع مفروض: الأعمدة رسم ثابت، وسطر اليوم/الرقم
            // يأخذ ارتفاعه الطبيعي عند مقياس خط الإعدادات.
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final day in pulse)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _pulseBar(
                              mInt(day['started']),
                              maxValue,
                              _navyAccent,
                              mBool(day['isToday']),
                            ),
                            const SizedBox(width: 2),
                            _pulseBar(
                              mInt(day['completed']),
                              maxValue,
                              AppColors.classicGold(isDark),
                              mBool(day['isToday']),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            mBool(day['isToday'])
                                ? 'اليوم'
                                : '${mDateTime(day['date'])?.day ?? ''}',
                            maxLines: 1,
                            softWrap: false,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: mBool(day['isToday'])
                                      ? AppColors.classicGold(isDark)
                                      : AppColors.classicHint(isDark),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _pulseBar(int value, int maxValue, Color color, bool today) {
    return Container(
      width: 6,
      height: maxValue == 0 ? 3 : 3 + (value / maxValue) * 58,
      decoration: BoxDecoration(
        color: color.withValues(alpha: value == 0 ? 0.22 : 0.9),
        borderRadius: BorderRadius.circular(2),
        border: today
            ? Border.all(color: AppColors.classicGold(_isDark), width: 0.8)
            : null,
      ),
    );
  }

  Widget _legendDot(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.classicText2(_isDark),
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
              ),
        ),
      ],
    );
  }

  Widget _heatCard(BuildContext context, Map<String, dynamic> center) {
    final isDark = _isDark;
    final heat = mList(center['heat']);
    return _card(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHead(
            context,
            'عبء الأقسام',
            Icons.grid_view_rounded,
            trailing: mStr(center['heatBusiest']),
          ),
          const SizedBox(height: 4),
          Text(
            'أعلى تزامن يومي في كل أسبوع من الأسابيع الأربعة القادمة',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                ),
          ),
          const SizedBox(height: 12),
          if (heat.isEmpty)
            Text(
              'لا مراحل مخططة في الأسابيع الأربعة القادمة.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                  ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                // عمود اسم القسم نسبة من العرض المتاح لا عرض ثابت،
                // والاسم يلتف كاملًا بدل أن يُقصّ بنقاط.
                final labelWidth =
                    (constraints.maxWidth * 0.3).clamp(72.0, 130.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: labelWidth),
                        for (var w = 1; w <= 4; w++)
                          Expanded(
                            child: Text(
                              'أسبوع $w',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: AppColors.classicHint(isDark),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                    height: 1.35,
                                  ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final row in heat) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: labelWidth,
                            child: Text(
                              mStr(row['dept']),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelLarge
                                  ?.copyWith(
                                    color: AppColors.classicText(isDark),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    height: 1.4,
                                  ),
                            ),
                          ),
                          for (var i = 0; i < 4; i++)
                            Expanded(
                              child: _heatCell(
                                context,
                                count: (row['counts'] is List &&
                                        (row['counts'] as List).length > i)
                                    ? mInt((row['counts'] as List)[i])
                                    : 0,
                                percent: (row['percents'] is List &&
                                        (row['percents'] as List).length > i)
                                    ? mInt((row['percents'] as List)[i])
                                    : 0,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _heatCell(BuildContext context, {required int count, required int percent}) {
    final isDark = _isDark;
    final color = percent >= 80
        ? AppColors.classicError(isDark)
        : percent >= 55
            ? AppColors.classicWarning(isDark)
            : percent >= 30
                ? AppColors.classicGold(isDark)
                : _navyAccent;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: count == 0 ? 0.06 : 0.16),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                ),
          ),
          Text(
            '$percent%',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
          ),
        ],
      ),
    );
  }

  Widget _ganttCard(BuildContext context, Map<String, dynamic> center) {
    final isDark = _isDark;
    final gantt = mList(center['gantt']);
    final weekDays = (center['weekDays'] is List
            ? center['weekDays'] as List
            : const [])
        .map((d) => mStr(d))
        .toList();
    return _card(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHead(
            context,
            'خط الأسبوع — مراحل وتسليمات',
            Icons.view_timeline_rounded,
            trailing: mStr(center['weekLabel']),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final day in weekDays)
                Expanded(
                  child: Text(
                    day,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.classicHint(isDark),
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          height: 1.35,
                        ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (gantt.isEmpty)
            Text(
              'لا مراحل في خط هذا الأسبوع.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                  ),
            )
          else
            for (final row in gantt) ...[
              Material(
                color: AppColors.classicInner(isDark),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: InkWell(
                  onTap: () => _openLink(mMap(row['link'])),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                '${mStr(row['client'])} · ${mStr(row['orderCode'])}',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                      color: AppColors.classicText(isDark),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      height: 1.4,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              flex: 2,
                              child: Text(
                                mStr(row['label']),
                                textAlign: TextAlign.end,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: _toneColor(mStr(row['tone'])),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                      height: 1.4,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            final start = (mNum(row['startPct']) / 100) * width;
                            final barWidth =
                                (mNum(row['widthPct']) / 100) * width;
                            final todayX =
                                (mNum(center['todayPct']) / 100) * width;
                            return SizedBox(
                              height: 14,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: AppColors.classicCard(isDark),
                                        borderRadius:
                                            BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: start,
                                    width: barWidth.clamp(12, width),
                                    top: 2,
                                    bottom: 2,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: _toneColor(mStr(row['tone'])),
                                        borderRadius:
                                            BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: todayX,
                                    top: 0,
                                    bottom: 0,
                                    child: Container(
                                      width: 2,
                                      color: AppColors.classicGold(isDark),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _decisionsCard(BuildContext context, Map<String, dynamic> center) {
    final isDark = _isDark;
    final decisions = mList(center['decisions']);
    return _card(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHead(context, 'يحتاج قرارًا اليوم', Icons.campaign_rounded),
          const SizedBox(height: 10),
          if (decisions.isEmpty)
            Row(
              children: [
                Icon(
                  Icons.verified_rounded,
                  color: AppColors.classicSuccess(isDark),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'لا تنبيهات عاجلة اليوم — الإنتاج في مساره.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            )
          else
            for (final decision in decisions) ...[
              Material(
                color: AppColors.classicInner(isDark),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: InkWell(
                  onTap: () => _openReportFiltered(
                    mStr(decision['reportKey']),
                    mStr(decision['status']).isEmpty
                        ? null
                        : mStr(decision['status']),
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          mStr(decision['tone']) == 'red'
                              ? Icons.warning_amber_rounded
                              : mStr(decision['tone']) == 'teal'
                                  ? Icons.bar_chart_rounded
                                  : Icons.schedule_rounded,
                          color: _toneColor(mStr(decision['tone'])),
                          size: 21,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                mStr(decision['title']),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: AppColors.classicText(isDark),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                      height: 1.4,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                mStr(decision['detail']),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: AppColors.classicText2(isDark),
                                      height: 1.45,
                                    ),
                              ),
                              if (mStr(decision['chip']).isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Align(
                                  alignment:
                                      AlignmentDirectional.centerStart,
                                  child: StatusBadge(
                                    label: mStr(decision['chip']),
                                    color: _toneColor(mStr(decision['tone'])),
                                    icon: Icons.flag_rounded,
                                    small: true,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  (IconData, Color) _reportStyle(String key) {
    final isDark = _isDark;
    return switch (key) {
      'stages' => (Icons.bar_chart_rounded, AppColors.classicGold(isDark)),
      'delays' => (Icons.schedule_rounded, AppColors.classicError(isDark)),
      'load' => (Icons.layers_rounded, _navyAccent),
      'maintenance' => (Icons.build_rounded, AppColors.classicWarning(isDark)),
      'materials' => (Icons.inventory_2_rounded, _navyAccent),
      'samples' => (Icons.science_rounded, AppColors.classicGold(isDark)),
      'profit' => (Icons.payments_rounded, AppColors.classicGold(isDark)),
      _ => (Icons.assessment_rounded, AppColors.classicGold(isDark)),
    };
  }

  Widget _reportCard(BuildContext context, Map<String, dynamic> report) {
    final isDark = _isDark;
    final key = mStr(report['key']);
    final (icon, color) = _reportStyle(key);
    final selected = _selected != null && mStr(_selected!['key']) == key;
    return Material(
      color: isDark ? AppPalette.slate800 : Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.xxl),
      child: InkWell(
        onTap: () => _openReport(key),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xxl),
            border: Border.all(
              color: selected
                  ? AppColors.gold.withValues(alpha: 0.75)
                  : AppColors.divider(isDark),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.navy
                          : color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: selected
                          ? Border.all(
                              color: AppColors.gold.withValues(alpha: 0.65),
                            )
                          : null,
                    ),
                    child: Icon(
                      icon,
                      color: selected ? AppColors.gold : color,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mStr(report['title']),
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                color: AppColors.classicText(isDark),
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          mStr(report['description']),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: AppColors.classicText2(isDark),
                                height: 1.45,
                              ),
                        ),
                        if (mBool(report['restricted'])) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: StatusBadge(
                              label: 'مقيد الصلاحية',
                              color: AppColors.classicWarning(isDark),
                              icon: Icons.lock_rounded,
                              small: true,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _miniVisual(context, report),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      mStr(report['indicator']),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.classicText(isDark),
                            fontWeight: FontWeight.w700,
                            height: 1.4,
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'فتح التقرير',
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: AppColors.classicGold(isDark),
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_left_rounded,
                    color: AppColors.classicGold(isDark),
                    size: 19,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniVisual(BuildContext context, Map<String, dynamic> report) {
    final isDark = _isDark;
    switch (mStr(report['miniKind'])) {
      case 'bars':
        final bars = mList(report['bars']);
        if (bars.isEmpty) return _miniEmpty(context);
        final maxValue = bars.fold<double>(
          0,
          (a, b) => a > mNum(b['value']) ? a : mNum(b['value']),
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            final labelWidth =
                (constraints.maxWidth * 0.38).clamp(84.0, 150.0);
            return Column(
              children: [
                for (final bar in bars.take(5)) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: labelWidth,
                        child: Text(
                          mStr(bar['display'], mStr(bar['label'])),
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                color: AppColors.classicText2(isDark),
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                                height: 1.4,
                              ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: maxValue == 0
                                ? 0
                                : (mNum(bar['value']) / maxValue).clamp(0, 1),
                            minHeight: 9,
                            color: _toneColor(mStr(bar['tone'])),
                            backgroundColor: AppColors.classicInner(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            );
          },
        );
      case 'stack':
        final segments = mList(report['segments']);
        final stats = mList(report['statLines']);
        if (segments.isEmpty && stats.isEmpty) return _miniEmpty(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (segments.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: SizedBox(
                  height: 13,
                  child: Row(
                    children: [
                      for (final segment in segments)
                        Expanded(
                          flex: mNum(segment['percent']).round().clamp(1, 100),
                          child: Container(
                            color: _toneColor(mStr(segment['tone'])),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (final segment in segments)
                    _legendDot(
                      context,
                      _toneColor(mStr(segment['tone'])),
                      '${mStr(segment['label'])} ${mQty(segment['percent'])}%',
                    ),
                ],
              ),
            ],
            for (final stat in stats) _statLine(context, stat),
          ],
        );
      case 'gauge':
        final percent = mNum(report['gaugePercent']).clamp(0, 100);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 54,
                  height: 54,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: percent / 100,
                        strokeWidth: 6,
                        color: AppColors.classicGold(isDark),
                        backgroundColor: AppColors.classicInner(isDark),
                      ),
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(7),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${percent.round()}%',
                              maxLines: 1,
                              softWrap: false,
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
                    children: [
                      for (final stat in mList(report['statLines']))
                        _statLine(context, stat),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      case 'stats':
        final stats = mList(report['statLines']);
        if (stats.isEmpty) return _miniEmpty(context);
        return Column(
          children: [for (final stat in stats) _statLine(context, stat)],
        );
      default:
        return _miniEmpty(context);
    }
  }

  Widget _miniEmpty(BuildContext context) {
    return Text(
      'لا بيانات في الفترة المختارة.',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.classicText2(_isDark),
          ),
    );
  }

  Widget _statLine(BuildContext context, Map<String, dynamic> stat) {
    final isDark = _isDark;
    final tone = mStr(stat['tone']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              mStr(stat['label']),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              mStr(stat['value'], '—'),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tone.isEmpty
                        ? AppColors.classicText(isDark)
                        : _toneColor(tone),
                    fontWeight: FontWeight.w900,
                    height: 1.4,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _permissionsCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.shield_rounded,
                color: AppColors.gold,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'الصلاحيات محفوظة في كل رقم',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(true),
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        height: 1.4,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'التقارير التشغيلية والصيانة لأصحاب بواباتها، وتكلفة '
            'الصيانة وتفاصيل الجزاء والمتسبب لأصحابها فقط على '
            'الخادم، وفي الشاشة والبحث والتصدير والطباعة معًا. '
            'وكل تقرير بنفس القوة: فلاتر وتصدير وطباعة وفتح للصف.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.goldLight,
                  height: 1.55,
                ),
          ),
        ],
      ),
    );
  }

  Widget _detailCard(BuildContext context, Map<String, dynamic> report) {
    final isDark = _isDark;
    final rows = mList(report['rows']);
    final columns = _columnsOf(report);
    List<String> options(String key) =>
        (report[key] is List ? report[key] as List : const [])
            .map((o) => mStr(o))
            .where((o) => o.isNotEmpty)
            .toList();
    return Container(
      key: _detailKey,
      child: _card(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionHead(
              context,
              mStr(report['title']),
              _reportStyle(mStr(report['key'])).$1,
              trailing: '${rows.length} صف',
            ),
            const SizedBox(height: 4),
            Text(
              mStr(report['description']),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.45,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              mStr(report['indicator']),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 14),
            _responsivePair(
              context,
              MDateField(
                label: 'من تاريخ',
                value: _from,
                onChanged: (d) {
                  if (d != null) {
                    setState(() {
                      _from = d;
                      _preset = 'custom';
                    });
                  }
                },
              ),
              MDateField(
                label: 'إلى تاريخ',
                value: _to,
                onChanged: (d) {
                  if (d != null) {
                    setState(() {
                      _to = d;
                      _preset = 'custom';
                    });
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            MDropdown(
              label: 'القسم / التصنيف',
              value: _dept,
              options: options('deptOptions'),
              hint: 'كل الأقسام',
              onChanged: (v) => setState(() => _dept = v),
            ),
            const SizedBox(height: 12),
            MDropdown(
              label: 'المسؤول',
              value: _responsible,
              options: options('responsibleOptions'),
              hint: 'كل المسؤولين',
              onChanged: (v) => setState(() => _responsible = v),
            ),
            const SizedBox(height: 12),
            MDropdown(
              label: 'الحالة',
              value: _status,
              options: options('statusOptions'),
              hint: 'كل الحالات',
              onChanged: (v) => setState(() => _status = v),
            ),
            const SizedBox(height: 12),
            MSearchBar(
              controller: _search,
              hint: 'عميل أو فاتورة أو منتج أو مرحلة...',
              onSearch: _load,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            _responsivePair(
              context,
              MActionButton(
                label: 'تطبيق',
                icon: Icons.check_rounded,
                color: AppColors.classicGold(isDark),
                onTap: _load,
              ),
              MActionButton(
                label: 'مسح الكل',
                icon: Icons.clear_all_rounded,
                color: AppColors.classicText2(isDark),
                onTap: _clearFilters,
              ),
            ),
            const SizedBox(height: 16),
            if (rows.isEmpty)
              const AppEmpty(
                message: 'لا صفوف في هذا التقرير بالفلاتر الحالية',
                hint: 'غيّر الفترة أو امسح الفلاتر',
                icon: Icons.search_off_rounded,
              )
            else
              for (final row in rows) ...[
                _rowCard(context, columns, row),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  Widget _rowCard(
    BuildContext context,
    List<String> columns,
    Map<String, dynamic> row,
  ) {
    final isDark = _isDark;
    final cells = _cellsOf(row);
    final link = mMap(row['link']);
    final hasLink = mStr(link['kind']).isNotEmpty;
    return Material(
      color: AppColors.classicInner(isDark),
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: hasLink ? () => _openLink(link) : null,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      cells.isEmpty ? '—' : cells.first,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.classicText(isDark),
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                    ),
                  ),
                  if (hasLink)
                    Icon(
                      Icons.chevron_left_rounded,
                      color: AppColors.classicGold(isDark),
                      size: 20,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              for (var i = 1; i < cells.length; i++)
                mInfoLine(
                  context,
                  isDark,
                  i < columns.length ? columns[i] : '',
                  cells[i],
                  strong: cells[i] == 'محجوب' || cells[i] == 'محجوبة',
                ),
              if (row['detail'] is Map) ...[
                const SizedBox(height: 10),
                MActionButton(
                  label: 'تفاصيل الجزاء',
                  icon: Icons.gavel_rounded,
                  color: AppColors.classicGold(isDark),
                  onTap: () => _showPenaltyDetail(mMap(row['detail'])),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// ورقة تفاصيل الجزاء: كل الحقول التي أرسلها الخادم لصاحب
  /// البوابة، ببلاطات منظمة بلغة طلب إذن. لا تُفتح إلا بوجود
  /// detail فعلي من الخادم.
  void _showPenaltyDetail(Map<String, dynamic> detail) {
    final isDark = _isDark;
    final fields = <(String, String, IconData)>[
      ('أمر الصيانة', '#${mInt(detail['maintenanceId'])}', Icons.build_rounded),
      ('سبب الخطأ', mStr(detail['reasonClass'], '—'), Icons.error_outline_rounded),
      ('المتسبب', mStr(detail['responsible'], '—'), Icons.person_rounded),
      ('قرار الجزاء', mStr(detail['decision'], '—'), Icons.gavel_rounded),
      ('نوع الجزاء', mStr(detail['type'], '—'), Icons.category_rounded),
      ('عدد الأيام', mStr(detail['daysCount'], '—'), Icons.calendar_today_rounded),
      ('المبلغ الثابت', mStr(detail['fixedAmount'], '—'), Icons.payments_rounded),
      ('المبلغ المحسوب', mStr(detail['computedAmount'], '—'), Icons.calculate_rounded),
      ('حالة الجزاء', mStr(detail['status'], '—'), Icons.hourglass_top_rounded),
      ('شهر الخصم', mStr(detail['targetMonth'], '—'), Icons.calendar_month_rounded),
      ('تاريخ التسجيل', mStr(detail['createdAt'], '—'), Icons.schedule_rounded),
      ('تاريخ الاعتماد', mStr(detail['approvedAt'], '—'), Icons.verified_rounded),
      ('سبب الجزاء', mStr(detail['reason'], '—'), Icons.notes_rounded),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppPalette.slate800 : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
      ),
      builder: (sheetContext) {
        final largeFont =
            MediaQuery.textScalerOf(sheetContext).scale(10) > 12;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _sectionHead(
                    sheetContext,
                    'تفاصيل الجزاء',
                    Icons.gavel_rounded,
                    trailing: mStr(detail['status']),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final tileWidth = largeFont
                          ? constraints.maxWidth
                          : (constraints.maxWidth - AppSpacing.sm) / 2;
                      return Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final field in fields)
                            SizedBox(
                              width: tileWidth,
                              child: Container(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.03)
                                      : AppPalette.slate50,
                                  borderRadius: AppRadius.all(AppRadius.md),
                                  border: Border.all(
                                    color: AppColors.divider(isDark),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          field.$3,
                                          size: 16,
                                          color: AppColors.goldDark,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            field.$1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium
                                                ?.copyWith(
                                                  color: AppColors
                                                      .textSecondary(isDark),
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      field.$2,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: AppColors.classicText(isDark),
                                            fontWeight: FontWeight.w800,
                                            height: 1.45,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
