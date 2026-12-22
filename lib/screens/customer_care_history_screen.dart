import 'dart:async';

import '../widgets/app_snackbar.dart';

import 'dart:io';

import 'package:excel/excel.dart' as excel;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/customer_care_service.dart';
import '../services/theme_service.dart';
import '../widgets/design_kit.dart';

import '../widgets/app_drawer.dart';

/// سجل خدمة العملاء — هيدر كحلي وبحث حبة بيضاء، فلاتر مصدر/حالة/فترة
/// بقوائم بحث، إحصائيات نتائج، وكروت منظمة شبكة موسومة (الفارغ مخفي).
/// بلا خط مفروض: عائلة الخط وحجمه من إعدادات أحمد (الثيم).
class CustomerCareHistoryScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? initialFeedbackId;

  const CustomerCareHistoryScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialFeedbackId,
  });

  @override
  State<CustomerCareHistoryScreen> createState() =>
      _CustomerCareHistoryScreenState();
}

class _CustomerCareHistoryScreenState extends State<CustomerCareHistoryScreen> {
  final CustomerCareService _service = CustomerCareService();
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _outcomeStats = <Map<String, dynamic>>[];
  Map<String, dynamic> _capabilities = <String, dynamic>{};
  bool _loading = true;
  bool _loadingMore = false;
  bool _exporting = false;
  String? _error;
  String? _kind;
  String? _status;
  DateTime? _from;
  DateTime? _to;
  int _page = 1;
  bool _hasMore = false;
  Timer? _debounce;

  bool get _isDark => ThemeService().isDarkMode;
  bool _can(String key) => _capabilities[key] == true;
  bool get _hasFilters =>
      _kind != null ||
      _status != null ||
      _from != null ||
      _to != null ||
      _searchController.text.trim().isNotEmpty;

  static const Map<String, String> _kindNames = <String, String>{
    'Visit': 'زيارة معرض',
    'Delivery': 'بعد التسليم',
    'SalesInvoice': 'قبل التسليم',
    'ComplaintFollowUp': 'متابعة شكوى',
  };
  static const Map<String, String> _outcomeNames = <String, String>{
    'Positive': 'إيجابي',
    'Neutral': 'محايد',
    'Negative': 'سلبي',
    'NoAnswer': 'لم يرد',
    'NotInterested': 'غير مهتم',
    'CallbackLater': 'تواصل لاحقًا',
  };
  static const Map<String, String> _statusNames = <String, String>{
    'Done': 'تم',
    'Open': 'مفتوح',
    'Skipped': 'مُسقط',
  };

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
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  String _field(dynamic value) {
    final s = '${value ?? ''}'.trim();
    return (s.isEmpty || s == 'null') ? '' : s;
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
      final data = await _service.getHistory(
        dateFrom: _from,
        dateTo: _to,
        kind: _kind,
        status: _status,
        search: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
        feedbackId: widget.initialFeedbackId,
        page: append ? _page + 1 : 1,
      );
      final incoming = ((data['rows'] as List?) ?? const [])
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
          _page = _int(pagination['page']).clamp(1, 999999).toInt();
        }
        _outcomeStats = ((data['outcomeStats'] as List?) ?? const [])
            .map<Map<String, dynamic>>(_map)
            .toList();
        _capabilities = _map(data['capabilities']);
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

  void _searchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  Future<void> _pickDate(bool from) async {
    final value = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (value == null) return;
    setState(() {
      if (from) {
        _from = value;
      } else {
        _to = value;
      }
    });
    await _load();
  }

  void _clearFilters() {
    AppHaptics.tap();
    _debounce?.cancel();
    setState(() {
      _kind = null;
      _status = null;
      _from = null;
      _to = null;
      _searchController.clear();
    });
    _load();
  }

  Future<void> _hide(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.classicCard(_isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'إخفاء السجل',
          style: TextStyle(
            color: AppColors.classicText(_isDark),
            fontSize: 17,
            fontWeight: FontWeight.w900,
          ),
        ),
        content: Text(
          'هل تريد إخفاء هذا السجل من تقارير خدمة العملاء؟',
          style: TextStyle(
            color: AppColors.classicText2(_isDark),
            fontSize: 14,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'إلغاء',
              style: TextStyle(
                color: AppColors.classicText2(_isDark),
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.classicError(_isDark),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'إخفاء',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final result = await _service.hide(_int(row['FeedbackId']));
      if (!mounted) return;
      _message('${result['message'] ?? 'تم إخفاء السجل'}');
      await _load();
    } catch (error) {
      if (mounted) _message(error.toString(), error: true);
    }
  }

  Future<void> _export() async {
    if (_exporting || !_can('canExport')) return;
    setState(() => _exporting = true);
    try {
      final rows = await _service.getExportRows(
        dateFrom: _from,
        dateTo: _to,
        kind: _kind,
        status: _status,
        search: _searchController.text.trim(),
      );
      final workbook = excel.Excel.createExcel();
      final sheet = workbook['خدمة العملاء'];
      if (workbook.sheets.containsKey('Sheet1')) workbook.delete('Sheet1');
      sheet.appendRow(<excel.CellValue>[
        excel.TextCellValue('رقم'),
        excel.TextCellValue('المصدر'),
        excel.TextCellValue('العميل'),
        excel.TextCellValue('الهاتف'),
        excel.TextCellValue('الحالة'),
        excel.TextCellValue('النتيجة'),
        excel.TextCellValue('الرضا'),
        excel.TextCellValue('القناة'),
        excel.TextCellValue('ملاحظات العميل'),
        excel.TextCellValue('انطباع الموظف'),
        excel.TextCellValue('تاريخ الحدث'),
        excel.TextCellValue('موعد المتابعة'),
        excel.TextCellValue('المحرر'),
        excel.TextCellValue('تاريخ التسجيل'),
      ]);
      for (final row in rows) {
        sheet.appendRow(<excel.CellValue>[
          excel.IntCellValue(_int(row['FeedbackId'])),
          excel.TextCellValue(_kindName('${row['Kind'] ?? ''}')),
          excel.TextCellValue('${row['ClientName'] ?? ''}'),
          excel.TextCellValue('${row['Phone'] ?? ''}'),
          excel.TextCellValue(_statusName('${row['Status'] ?? ''}')),
          excel.TextCellValue(_outcomeName('${row['Outcome'] ?? ''}')),
          excel.TextCellValue(
            row['Satisfaction'] == null ? '' : '${row['Satisfaction']}/5',
          ),
          excel.TextCellValue('${row['Channel'] ?? ''}'),
          excel.TextCellValue('${row['Notes'] ?? ''}'),
          excel.TextCellValue('${row['EmployeeNotes'] ?? ''}'),
          excel.TextCellValue(_date(row['SourceDate'])),
          excel.TextCellValue(_date(row['NextCallDate'])),
          excel.TextCellValue('${row['CreatedBy'] ?? ''}'),
          excel.TextCellValue(_dateTime(row['CreatedAt'])),
        ]);
      }
      final bytes = workbook.save();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final directory = await getApplicationDocumentsDirectory();
      final file = File(
        '${directory.path}/CustomerCare_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx',
      );
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile(
              file.path,
              mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          text: 'تقرير خدمة العملاء',
        ),
      );
    } catch (error) {
      if (mounted) _message('تعذر التصدير: $error', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _message(String text, {bool error = false}) {
    AppSnackbar.show(
      context,
      text,
      type: AppSnackbar.typeFor(error ? AppColors.error : AppColors.success),
      backgroundColor: error ? AppColors.error : AppColors.success,
    );
  }

  int _outcomeCount(String outcome) {
    final row = _outcomeStats.where((item) => item['Outcome'] == outcome);
    return row.isEmpty ? 0 : _int(row.first['Count']);
  }

  // ═══════════ قوائم بحث للفلاتر (مصدر / حالة) ═══════════
  Future<void> _pickFromList({
    required String title,
    required String allLabel,
    required Map<String, String> options,
    required String? current,
    required ValueChanged<String?> onPicked,
  }) async {
    AppHaptics.tap();
    String query = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.classicCard(_isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, setSheetState) {
          final entries = <MapEntry<String?, String>>[
            MapEntry(null, allLabel),
            ...options.entries,
          ].where((e) => query.isEmpty || e.value.contains(query)).toList();
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                18,
                12,
                18,
                MediaQuery.of(sheetContext).viewInsets.bottom + 18,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _sheetHandle(),
                  const SizedBox(height: 14),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      title,
                      style: TextStyle(
                        color: AppColors.classicText(_isDark),
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (value) =>
                        setSheetState(() => query = value.trim()),
                    style: TextStyle(
                      color: AppColors.classicText(_isDark),
                      fontSize: 14,
                    ),
                    decoration: InputDecoration(
                      hintText: 'ابحث...',
                      hintStyle: TextStyle(
                        color: AppColors.classicHint(_isDark),
                        fontSize: 13,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: AppColors.classicGold(_isDark),
                      ),
                      filled: true,
                      fillColor: AppColors.classicInner(_isDark),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: const BorderSide(
                          color: AppColors.gold,
                          width: 1.4,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'لا توجد نتائج مطابقة',
                        style: TextStyle(
                          color: AppColors.classicText2(_isDark),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: entries.length,
                        itemBuilder: (_, index) {
                          final entry = entries[index];
                          final selected = entry.key == current;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 6,
                            ),
                            minTileHeight: 52,
                            leading: Icon(
                              selected
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: selected
                                  ? AppColors.classicGold(_isDark)
                                  : AppColors.classicText2(_isDark),
                            ),
                            title: Text(
                              entry.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.classicText(_isDark),
                                fontSize: 14.5,
                                fontWeight: selected
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                              ),
                            ),
                            onTap: () {
                              AppHaptics.selection();
                              Navigator.pop(sheetContext);
                              onPicked(entry.key);
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ═══════════ ورقة فلتر الفترة ═══════════
  Future<void> _openPeriod() async {
    AppHaptics.tap();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.classicCard(_isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, setSheetState) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _sheetHandle(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      color: AppColors.classicGold(_isDark),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'الفترة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.classicText(_isDark),
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (_from != null || _to != null)
                      TextButton.icon(
                        onPressed: () {
                          AppHaptics.tap();
                          setState(() {
                            _from = null;
                            _to = null;
                          });
                          setSheetState(() {});
                          _load();
                        },
                        icon: const Icon(
                          Icons.filter_alt_off_rounded,
                          size: 18,
                        ),
                        label: const Text(
                          'مسح الفترة',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _dateButton('من', _from, () async {
                        await _pickDate(true);
                        setSheetState(() {});
                      }),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _dateButton('إلى', _to, () async {
                        await _pickDate(false);
                        setSheetState(() {});
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      AppHaptics.tap();
                      Navigator.pop(sheetContext);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'تم',
                      style: TextStyle(
                        fontSize: 15,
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
    );
  }

  Widget _sheetHandle() => Container(
    width: 48,
    height: 4,
    decoration: BoxDecoration(
      color: AppColors.classicBorder(_isDark),
      borderRadius: BorderRadius.circular(4),
    ),
  );

  Widget _dateButton(String label, DateTime? date, VoidCallback onTap) =>
      OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.calendar_month_rounded, size: 18),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            date == null ? label : '$label: ${_dateAr(date)}',
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: _isDark ? Colors.white : AppColors.navy,
          side: BorderSide(color: AppColors.classicBorder(_isDark)),
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_CustomerCare_History'),
        backgroundColor: AppColors.classicBg(_isDark),
        body: Stack(
          children: [
            RefreshIndicator(
              color: AppColors.gold,
              onRefresh: _load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _header()),
                  SliverToBoxAdapter(child: _filterPills()),
                  SliverToBoxAdapter(child: _summary()),
                  if (_loading)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: AppLoading(
                          message: 'جاري تحميل سجل خدمة العملاء',
                        ),
                      ),
                    )
                  else if (_error != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: AppError(message: _error!, onRetry: _load),
                      ),
                    )
                  else if (_rows.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: AppEmpty(
                          message: 'لا توجد سجلات مطابقة',
                          hint: _hasFilters
                              ? 'غيّر الفلاتر أو الفترة الزمنية\nالفلتر الحالي: ${_filterDesc()}'
                              : 'غيّر الفلاتر أو الفترة الزمنية',
                          icon: Icons.history_rounded,
                          onRefresh: _hasFilters ? _clearFilters : _load,
                          refreshLabel: _hasFilters ? 'مسح الفلاتر' : 'تحديث',
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        18,
                        4,
                        18,
                        28,
                      ),
                      sliver: SliverList.builder(
                        itemCount: _rows.length + (_hasMore ? 1 : 0),
                        itemBuilder: (_, index) {
                          if (index == _rows.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 2, bottom: 6),
                              child: Center(
                                child: OutlinedButton.icon(
                                  onPressed: _loadingMore
                                      ? null
                                      : () {
                                          AppHaptics.tap();
                                          _load(append: true);
                                        },
                                  icon: _loadingMore
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.expand_more_rounded),
                                  label: const Text(
                                    'تحميل المزيد',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _isDark
                                        ? Colors.white
                                        : AppColors.navy,
                                    side: const BorderSide(
                                      color: AppColors.gold,
                                    ),
                                    minimumSize: const Size(180, 50),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _historyCard(_rows[index]),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (_exporting)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.25),
                  child: const Center(
                    child: CircularProgressIndicator(color: AppColors.gold),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _filterDesc() {
    final parts = <String>[];
    if (_kind != null) parts.add('المصدر: ${_kindName(_kind!)}');
    if (_status != null) parts.add('الحالة: ${_statusName(_status!)}');
    if (_from != null) parts.add('من ${_dateAr(_from)}');
    if (_to != null) parts.add('إلى ${_dateAr(_to)}');
    if (_searchController.text.trim().isNotEmpty) {
      parts.add('بحث: ${_searchController.text.trim()}');
    }
    return parts.join(' • ');
  }

  // ═══════════ الهيدر الكحلي + بحث حبة بيضاء ═══════════
  Widget _header() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navyLight, AppColors.navy],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const AppDrawerMenuButton(),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'سجل خدمة العملاء',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        height: 1.15,
                      ),
                    ),
                  ),
                  if (_can('canExport')) ...[
                    _headerCircleBtn(
                      Icons.file_download_rounded,
                      _exporting ? null : _export,
                      tooltip: 'تصدير Excel',
                    ),
                    const SizedBox(width: 8),
                  ],
                  _headerCircleBtn(Icons.refresh_rounded, _load),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: 44,
                height: 3,
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _searchController,
                onChanged: _searchChanged,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'العميل، الهاتف، أو الملاحظات',
                  hintStyle: TextStyle(
                    color: AppColors.navy.withValues(alpha: 0.5),
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.goldDark,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            size: 19,
                            color: AppColors.navy.withValues(alpha: 0.6),
                          ),
                          onPressed: () {
                            AppHaptics.tap();
                            _debounce?.cancel();
                            setState(() => _searchController.clear());
                            _load();
                          },
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(
                      color: AppColors.gold,
                      width: 1.4,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerCircleBtn(
    IconData icon,
    VoidCallback? onTap, {
    String? tooltip,
  }) {
    final button = Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: CircleBorder(
        side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap == null
            ? null
            : () {
                AppHaptics.tap();
                onTap();
              },
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white, size: 21),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }

  // ═══════════ حبوب الفلاتر: مصدر / حالة / فترة ═══════════
  Widget _filterPills() {
    final periodLabel = (_from == null && _to == null)
        ? 'كل الفترة'
        : '${_from == null ? '…' : _dateAr(_from)} — ${_to == null ? '…' : _dateAr(_to)}';
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 2),
      child: Row(
        children: [
          _filterPill(
            icon: Icons.category_outlined,
            label:
                'المصدر: ${_kind == null ? 'كل المصادر' : _kindName(_kind!)}',
            active: _kind != null,
            onTap: () => _pickFromList(
              title: 'المصدر',
              allLabel: 'كل المصادر',
              options: _kindNames,
              current: _kind,
              onPicked: (value) {
                setState(() => _kind = value);
                _load();
              },
            ),
          ),
          const SizedBox(width: 8),
          _filterPill(
            icon: Icons.flag_rounded,
            label:
                'الحالة: ${_status == null ? 'كل الحالات' : _statusName(_status!)}',
            active: _status != null,
            onTap: () => _pickFromList(
              title: 'الحالة',
              allLabel: 'كل الحالات',
              options: _statusNames,
              current: _status,
              onPicked: (value) {
                setState(() => _status = value);
                _load();
              },
            ),
          ),
          const SizedBox(width: 8),
          _filterPill(
            icon: Icons.calendar_month_rounded,
            label: 'الفترة: $periodLabel',
            active: _from != null || _to != null,
            onTap: _openPeriod,
          ),
          if (_hasFilters) ...[
            const SizedBox(width: 8),
            _filterPill(
              icon: Icons.filter_alt_off_rounded,
              label: 'مسح الفلاتر',
              active: false,
              danger: true,
              onTap: _clearFilters,
            ),
          ],
        ],
      ),
    );
  }

  Widget _filterPill({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    final fg = danger
        ? AppColors.classicError(_isDark)
        : active
        ? (_isDark ? AppColors.goldLight : Colors.white)
        : (_isDark ? Colors.white70 : AppColors.navy);
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active
              ? (_isDark
                    ? AppColors.gold.withValues(alpha: 0.22)
                    : AppColors.navy)
              : AppColors.classicCard(_isDark),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: danger
                ? AppColors.classicError(_isDark)
                : active
                ? (_isDark ? AppColors.gold : AppColors.navy)
                : AppColors.classicBorder(_isDark),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 13,
                fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                color: fg,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: fg),
          ],
        ),
      ),
    );
  }

  // ═══════════ إحصائيات النتائج ═══════════
  Widget _summary() {
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.classicCard(_isDark),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: _isDark ? 0.35 : 0.10),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.analytics_rounded,
                color: AppColors.classicGold(_isDark),
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'نتائج التواصل',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _isDark ? Colors.white : AppColors.navy,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _stat(
                'إيجابي',
                _outcomeCount('Positive'),
                AppColors.classicSuccess(_isDark),
                Icons.sentiment_very_satisfied_rounded,
              ),
              const SizedBox(width: 8),
              _stat(
                'محايد',
                _outcomeCount('Neutral'),
                AppColors.classicInfo(_isDark),
                Icons.sentiment_neutral_rounded,
              ),
              const SizedBox(width: 8),
              _stat(
                'سلبي',
                _outcomeCount('Negative'),
                AppColors.classicError(_isDark),
                Icons.sentiment_dissatisfied_rounded,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _stat(
                'لم يرد',
                _outcomeCount('NoAnswer'),
                AppColors.classicWarning(_isDark),
                Icons.phone_missed_rounded,
              ),
              const SizedBox(width: 8),
              _stat(
                'غير مهتم',
                _outcomeCount('NotInterested'),
                AppColors.classicText2(_isDark),
                Icons.block_rounded,
              ),
              const SizedBox(width: 8),
              _stat(
                'اتصال لاحق',
                _outcomeCount('CallbackLater'),
                AppColors.classicGold(_isDark),
                Icons.event_repeat_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, int count, Color color, IconData icon) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_isDark),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 5),
          Text(
            '$count',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _isDark ? Colors.white : AppColors.navy,
              fontSize: 20,
              fontWeight: FontWeight.w900,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.classicText2(_isDark),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );

  // ═══════════ كارت السجل: كل البيانات منظمة ═══════════
  Widget _historyCard(Map<String, dynamic> row) {
    final outcome = '${row['Outcome'] ?? ''}';
    final status = '${row['Status'] ?? ''}';
    final color = _outcomeColor(outcome);
    final highlighted =
        widget.initialFeedbackId != null &&
        _int(row['FeedbackId']) == widget.initialFeedbackId;
    final phone = _field(row['Phone']);
    final channel = _field(row['Channel']);
    final createdBy = _field(row['CreatedBy']);
    final notes = _field(row['Notes']);
    final employeeNotes = _field(row['EmployeeNotes']);
    final sourceDate = _dateAr(row['SourceDate']);
    final nextDate = row['NextCallDate'] == null
        ? '—'
        : _dateAr(row['NextCallDate']);
    final createdAt = _dateTimeAr(row['CreatedAt']);

    final meta = <_Meta>[
      _Meta(
        'المصدر',
        _kindName('${row['Kind'] ?? ''}'),
        Icons.category_outlined,
      ),
      if (phone.isNotEmpty)
        _Meta('الهاتف', phone, Icons.smartphone_rounded, ltr: true),
      _Meta('الحالة', _statusName(status), Icons.flag_rounded),
      _Meta(
        'النتيجة',
        _outcomeName(outcome),
        _outcomeIcon(outcome),
        valueColor: color,
      ),
      if (row['Satisfaction'] != null)
        _Meta(
          'الرضا',
          '${row['Satisfaction']}/5',
          Icons.star_rounded,
          stars: _int(row['Satisfaction']).clamp(0, 5).toInt(),
        ),
      if (channel.isNotEmpty) _Meta('القناة', channel, Icons.forum_outlined),
      if (sourceDate != '—')
        _Meta('تاريخ الحدث', sourceDate, Icons.event_rounded, oneLine: true),
      if (nextDate != '—')
        _Meta(
          'موعد المتابعة',
          nextDate,
          Icons.event_repeat_rounded,
          oneLine: true,
          valueColor: AppColors.classicGold(_isDark),
        ),
      if (createdBy.isNotEmpty)
        _Meta('المحرر', createdBy, Icons.person_outline_rounded),
      if (createdAt != '—')
        _Meta(
          'تاريخ التسجيل',
          createdAt,
          Icons.calendar_month_rounded,
          oneLine: true,
        ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: highlighted
            ? AppColors.gold.withValues(alpha: _isDark ? 0.10 : 0.07)
            : AppColors.classicCard(_isDark),
        borderRadius: BorderRadius.circular(24),
        border: highlighted
            ? Border.all(color: AppColors.gold, width: 2)
            : null,
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: _isDark ? 0.35 : 0.07),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        // بلا IntrinsicHeight: شبكة البيانات LayoutBuilder، والشريط
        // PositionedDirectional بارتفاع الكارت نفسه.
        child: Stack(
          children: [
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: 5,
              child: Container(color: color),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 5),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: color.withValues(
                              alpha: _isDark ? 0.22 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            _outcomeIcon(outcome),
                            color: color,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${row['ClientName'] ?? 'عميل'}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.classicText(_isDark),
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w900,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _kindName('${row['Kind'] ?? ''}'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.classicText2(_isDark),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _badge(
                          '${_statusName(status)} — ${_outcomeName(outcome)}',
                          color,
                        ),
                      ],
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.classicBorder(_isDark),
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) => _metaGrid(
                          meta,
                          single:
                              constraints.maxWidth < 260 ||
                              MediaQuery.textScalerOf(context).scale(1) > 1.3,
                        ),
                      ),
                    ],
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _noteBox(
                        'ملاحظات العميل',
                        notes,
                        Icons.sticky_note_2_outlined,
                        AppColors.classicText2(_isDark),
                      ),
                    ],
                    if (employeeNotes.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _noteBox(
                        'انطباع الموظف',
                        employeeNotes,
                        Icons.badge_outlined,
                        AppColors.classicGold(_isDark),
                      ),
                    ],
                    if (_can('canHide')) ...[
                      const SizedBox(height: 14),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.classicBorder(_isDark),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            AppHaptics.tap();
                            _hide(row);
                          },
                          icon: const Icon(
                            Icons.visibility_off_outlined,
                            size: 19,
                          ),
                          label: const Text(
                            'إخفاء السجل',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.classicError(_isDark),
                            side: BorderSide(
                              color: AppColors.classicError(_isDark),
                            ),
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _noteBox(String label, String text, IconData icon, Color color) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.classicInner(_isDark),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              text,
              style: TextStyle(
                color: AppColors.classicText(_isDark),
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
          ],
        ),
      );

  Widget _badge(String text, Color color) => Container(
    constraints: const BoxConstraints(maxWidth: 140),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: _isDark ? 0.22 : 0.12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      maxLines: 2,
      textAlign: TextAlign.center,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: color,
        fontSize: 11.5,
        fontWeight: FontWeight.w900,
      ),
    ),
  );

  Widget _metaGrid(List<_Meta> meta, {bool single = false}) {
    final rows = <Widget>[];
    final step = single ? 1 : 2;
    for (var i = 0; i < meta.length; i += step) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _metaCell(meta[i])),
            if (!single) ...[
              const SizedBox(width: 8),
              Expanded(
                child: i + 1 < meta.length
                    ? _metaCell(meta[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _metaCell(_Meta m) {
    final valueStyle = TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w800,
      height: 1.3,
      color: m.valueColor ?? (_isDark ? Colors.white : AppColors.navy),
    );
    Widget value = Text(
      m.value,
      maxLines: m.oneLine ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: valueStyle,
    );
    if (m.oneLine) {
      value = FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(m.value, maxLines: 1, softWrap: false, style: valueStyle),
      );
    }
    if (m.ltr) {
      value = Align(
        alignment: AlignmentDirectional.centerStart,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            m.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: valueStyle,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_isDark),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(m.icon, size: 16, color: AppColors.classicText2(_isDark)),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: AppColors.classicText2(_isDark),
                  ),
                ),
                const SizedBox(height: 2),
                value,
                if (m.stars != null) ...[
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(
                      5,
                      (index) => Icon(
                        index < m.stars!
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        size: 15,
                        color: AppColors.classicWarning(_isDark),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _kindName(String value) => _kindNames[value] ?? value;
  String _outcomeName(String value) => _outcomeNames[value] ?? value;
  String _statusName(String value) => _statusNames[value] ?? value;

  IconData _outcomeIcon(String outcome) => switch (outcome) {
    'Positive' => Icons.sentiment_very_satisfied_rounded,
    'Neutral' => Icons.sentiment_neutral_rounded,
    'Negative' => Icons.sentiment_dissatisfied_rounded,
    'NoAnswer' => Icons.phone_missed_rounded,
    'NotInterested' => Icons.block_rounded,
    'CallbackLater' => Icons.event_repeat_rounded,
    _ => Icons.help_outline_rounded,
  };

  Color _outcomeColor(String outcome) => switch (outcome) {
    'Positive' => AppColors.classicSuccess(_isDark),
    'Neutral' => AppColors.classicInfo(_isDark),
    'Negative' => AppColors.classicError(_isDark),
    'NoAnswer' => AppColors.classicWarning(_isDark),
    'NotInterested' => AppColors.classicText2(_isDark),
    'CallbackLater' => AppColors.classicGold(_isDark),
    _ => _isDark ? Colors.white : AppColors.navy,
  };

  /// صيغة التصدير كما هي حرفيًا (Excel) — لا تتغير بالتصميم.
  String _date(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    return date == null ? '—' : DateFormat('yyyy/MM/dd').format(date);
  }

  String _dateTime(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    return date == null ? '—' : DateFormat('yyyy/MM/dd HH:mm').format(date);
  }

  /// تاريخ عربي في سطر واحد للواجهة: 17 ديسمبر 2025
  String _dateAr(dynamic value) {
    final date = value is DateTime
        ? value
        : DateTime.tryParse('${value ?? ''}');
    return date == null ? '—' : DateFormat('d MMM yyyy', 'ar').format(date);
  }

  String _dateTimeAr(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    return date == null
        ? '—'
        : DateFormat('d MMM yyyy - h:mm a', 'ar').format(date);
  }
}

/// خلية شبكة موسومة في كارت السجل.
class _Meta {
  final String label;
  final String value;
  final IconData icon;
  final bool ltr;
  final bool oneLine;
  final int? stars;
  final Color? valueColor;

  const _Meta(
    this.label,
    this.value,
    this.icon, {
    this.ltr = false,
    this.oneLine = false,
    this.stars,
    this.valueColor,
  });
}
