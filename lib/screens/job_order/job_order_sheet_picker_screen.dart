import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/job_order_module_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'job_order_sheet_screen.dart';

/// طباعة ورقة الجوب أوردر باختيار المنتجات — ببوابة الورقة
/// نفسها، والبائع محصور في عملائه (الخادم يفرضها قبل أي بحث). الاختيار لا يشترط
/// ربط المنتج بفاتورة: منتج الفاتورة يأتي بعميله وهاتفه ورقم
/// فاتورته، ومنتج الكتالوج بلا فاتورة صراحة. البحث بالعميل أو
/// الهاتف أو اسم المنتج أو كوده (رقم المنتج نفسه) أو رقم
/// الفاتورة، والفلترة على الخادم قبل حد النتائج. لا أسعار.
class JobOrderSheetPickerScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// اختيارات ابتدائية عند «تعديل الاختيار» من الورقة.
  final List<Map<String, dynamic>>? initialSelectedRows;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const JobOrderSheetPickerScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialSelectedRows,
    this.debugSnapshot,
  });

  @override
  State<JobOrderSheetPickerScreen> createState() =>
      _JobOrderSheetPickerScreenState();
}

class _JobOrderSheetPickerScreenState
    extends State<JobOrderSheetPickerScreen> {
  final JobOrderModuleService _service = JobOrderModuleService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  List<Map<String, dynamic>> _rows = [];
  int _limit = 50;

  /// الاختيارات محفوظة بمفتاحها عبر عمليات البحث المتتالية حتى
  /// تجميع منتجات من فواتير مختلفة في ورقة واحدة (للبائع من عملائه فقط).
  final Map<String, Map<String, dynamic>> _selected = {};

  bool _loading = true;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  static String _keyOf(Map<String, dynamic> row) {
    final detailId = mInt(row['detailId']);
    return detailId > 0 ? 'd:$detailId' : 'p:${mInt(row['productId'])}';
  }

  @override
  void initState() {
    super.initState();
    for (final row in widget.initialSelectedRows ?? const []) {
      if (mInt(row['productId']) > 0) _selected[_keyOf(row)] = row;
    }
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _apply(snapshot);
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _apply(Map<String, dynamic> data) {
    _rows = mList(data['rows']);
    _limit = mInt(data['limit']) > 0 ? mInt(data['limit']) : 50;
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.searchSheetProducts(
        search: _searchController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _apply(data);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  void _toggle(Map<String, dynamic> row) {
    final key = _keyOf(row);
    setState(() {
      if (_selected.containsKey(key)) {
        _selected.remove(key);
      } else {
        _selected[key] = row;
      }
    });
  }

  Future<void> _openSheet() async {
    if (_selected.isEmpty) return;
    final selections = _selected.values
        .map((row) => <String, dynamic>{
              'productId': mInt(row['productId']),
              if (mInt(row['detailId']) > 0) 'detailId': mInt(row['detailId']),
            })
        .toList();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobOrderSheetScreen(
          invoiceId: null,
          selections: selections,
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
  }

  /// سطر هاتف معزول الاتجاه LTR داخل البطاقة العربية.
  Widget _phoneLine(bool isDark, String phone) {
    if (phone.isEmpty) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              'الهاتف',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                phone,
                textAlign: TextAlign.right,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rowCard(bool isDark, Map<String, dynamic> row) {
    final textTheme = Theme.of(context).textTheme;
    final selected = _selected.containsKey(_keyOf(row));
    final hasInvoice = mInt(row['invoiceId']) > 0;
    final gold = AppColors.classicGold(isDark);
    return AppCard(
      onTap: () => _toggle(row),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? gold : AppColors.classicText2(isDark),
                size: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mStr(row['productName'], 'منتج'),
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'الكود ${mStr(row['code'], '${mInt(row['productId'])}')}',
                      style: textTheme.bodySmall?.copyWith(
                        color: gold,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: StatusBadge(
                  label: hasInvoice ? 'من فاتورة' : 'بدون فاتورة',
                  color: hasInvoice
                      ? AppColors.classicInfo(isDark)
                      : AppColors.classicWarning(isDark),
                  small: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: AppColors.classicBorder(isDark), height: 1),
          const SizedBox(height: 8),
          if (mStr(row['partyName']).isNotEmpty)
            mInfoLine(context, isDark, 'العميل', mStr(row['partyName'])),
          _phoneLine(isDark, mStr(row['partyPhone'])),
          if (hasInvoice)
            mInfoLine(context, isDark, 'رقم الفاتورة',
                mStr(row['invoiceNumber']),
                strong: true),
          if (hasInvoice && mStr(row['invoiceDate']).isNotEmpty)
            mInfoLine(context, isDark, 'تاريخ الفاتورة',
                mDate(row['invoiceDate'])),
          if (hasInvoice && mStr(row['dueDate']).isNotEmpty)
            mInfoLine(
                context, isDark, 'تاريخ التسليم', mDate(row['dueDate'])),
          if (mStr(row['quantityText']).isNotEmpty)
            mInfoLine(
                context, isDark, 'الكمية', mStr(row['quantityText'])),
          if (mInt(row['periodDays']) > 0)
            mInfoLine(context, isDark, 'مدة التصنيع',
                '${mInt(row['periodDays'])} يوم'),
        ],
      ),
    );
  }

  Widget _selectedStrip(bool isDark) {
    if (_selected.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'المختار (${_selected.length})',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in _selected.entries)
              InputChip(
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Text(
                    '${mStr(entry.value['productName'], 'منتج')} · '
                    '${mStr(entry.value['code'])}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                onDeleted: () => _toggle(entry.value),
                deleteIcon: const Icon(Icons.close_rounded, size: 16),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'طباعة الجوب أوردر',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              color: AppColors.classicGold(isDark),
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  mAnchor(
                    context,
                    icon: Icons.print_rounded,
                    title: 'اختيار منتجات الورقة',
                    subtitle:
                        'ابحث واختر منتجات من فواتير مختلفة أو بلا فاتورة، ثم اعرض الورقة واطبعها',
                  ),
                  const SizedBox(height: 12),
                  MSearchBar(
                    controller: _searchController,
                    hint:
                        'ابحث بالعميل أو الهاتف أو المنتج أو كوده أو رقم الفاتورة…',
                    onSearch: _load,
                    onChanged: _onSearchChanged,
                  ),
                  const SizedBox(height: 12),
                  _selectedStrip(isDark),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 56),
                      child: AppLoading(message: 'جارٍ بحث المنتجات…'),
                    )
                  else if (_error != null)
                    AppError(message: _error!, onRetry: _load)
                  else if (_rows.isEmpty)
                    AppEmpty(
                      message: 'لا توجد منتجات مطابقة للبحث',
                      hint: 'جرّب اسم العميل أو رقم الهاتف أو كود المنتج',
                      icon: Icons.search_off_rounded,
                      onRefresh: _load,
                    )
                  else ...[
                    if (_rows.length >= _limit)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          'تظهر أول $_limit نتيجة — ضيّق البحث للوصول لمنتجات أقدم',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.classicText2(isDark),
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ),
                    for (final row in _rows) ...[
                      _rowCard(isDark, row),
                      const SizedBox(height: 10),
                    ],
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              border: Border(
                top: BorderSide(color: AppColors.classicBorder(isDark)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _selected.isEmpty
                        ? 'لم تختر منتجًا بعد'
                        : 'اخترت ${_selected.length} منتج',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GoldButton(
                    label: 'عرض وطباعة الورقة',
                    icon: Icons.print_rounded,
                    onPressed: _selected.isEmpty ? null : _openSheet,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
