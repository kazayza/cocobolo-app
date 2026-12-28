import 'dart:io';
import '../widgets/app_snackbar.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../widgets/app_states.dart';
import '../widgets/design_kit.dart';
import '../services/job_order_service.dart';
import '../services/theme_service.dart';
import 'invoice/invoice_details_screen.dart';

/// «تفاصيل أمر التشغيل» القديمة — بنود فاتورة البيع/التوريد
/// وصورها ومواصفاتها وبدائلها وطباعتها PDF (/api/job-orders/{id}).
/// ليست مكررة مع تفاصيل أمر التنفيذ الجديدة (اعتماد وعينة
/// وإسناد مهندس) ولا ورقة الجوب أوردر، فبقيت بوظيفتها وأُعيد
/// تصميمها بلغة «طلب إذن» المرجع المعتمد 2026-12-28: شريط نافي
/// بأيقونة ذهبية وكبسولة حالة، هيرو متدرج بقيمة ذهبية كبيرة
/// وصندوق زجاجي وحبوب، كروت بيضاء بكل البيانات، بلاطات نافي
/// بحد ذهبي، وشريط سفلي أبيض، وخط الإعدادات بلا فرض.
class JobOrderDetailsScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int transactionId;

  const JobOrderDetailsScreen({
    super.key,
    required this.userId,
    required this.username,
    required this.transactionId,
  });

  @override
  State<JobOrderDetailsScreen> createState() => _JobOrderDetailsScreenState();
}

class _JobOrderDetailsScreenState extends State<JobOrderDetailsScreen> {
  final JobOrderService _service = JobOrderService();
  Map<String, dynamic>? _order;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isDark => ThemeService().isDarkMode;
  Color get _textColor => AppColors.text(_isDark);
  Color get _secondaryTextColor => AppColors.textSecondary(_isDark);
  Map<String, dynamic> get _capabilities => _map(_order?['capabilities']);
  bool _can(String key) => _capabilities[key] == true;
  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;
  Color get _bgColor => _isDark ? AppPalette.navyInk : AppPalette.slate100;
  Color get _whiteCard => _isDark ? AppPalette.slate800 : Colors.white;
  bool get _delivered =>
      _order?['IsDelivered'] == true || _order?['IsDelivered'] == 1;
  bool get _purchase => '${_order?['TransactionType']}' == 'Purchase';

  String _arabicDate(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}')?.toLocal();
    if (date == null) return 'غير محدد';
    return '${DateFormat('d MMMM yyyy', 'ar').format(date)}'
        ' • ${DateFormat('EEEE', 'ar').format(date)}';
  }
  List<Map<String, dynamic>> get _items =>
      ((_order?['items'] as List?) ?? const <dynamic>[])
          .map<Map<String, dynamic>>(_map)
          .toList();

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getJobOrder(widget.transactionId);
      if (!mounted) return;
      setState(() {
        _order = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          title: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: AppRadius.all(AppRadius.xs),
                ),
                child: Icon(
                  _purchase
                      ? Icons.local_shipping_rounded
                      : Icons.factory_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${_order?['ReferenceNumber'] ?? 'أمر التشغيل'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      _purchase ? 'تفاصيل أمر التوريد' : 'تفاصيل أمر التشغيل',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: <Widget>[
            if (!_loading && _order != null)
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
                    _delivered ? 'تم التسليم' : 'غير مسلّم',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ),
            IconButton(
              tooltip: 'تحديث',
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        bottomNavigationBar:
            !_loading && _error == null && _order != null
                ? _bottomBar()
                : null,
        body: _loading
            ? const AppLoading()
            : _error != null
                ? AppError(message: _error!, onRetry: _load)
                : _body(),
      ),
    );
  }

  Widget _bottomBar() {
    final printButton = FilledButton.icon(
      onPressed: _busy ? null : _sharePdf,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.navy,
        disabledBackgroundColor: AppColors.gold,
        disabledForegroundColor: AppColors.navy,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.lg),
        ),
      ),
      icon: _busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.navy,
              ),
            )
          : const Icon(Icons.print_rounded, size: 19),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _busy ? 'جاري الإنشاء...' : 'طباعة ومشاركة',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm + 2,
        AppSpacing.lg,
        AppSpacing.md + 2,
      ),
      decoration: BoxDecoration(
        color: _whiteCard,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            Expanded(child: printButton),
            if (_can('canOpenInvoices')) ...<Widget>[
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => InvoiceDetailsScreen(
                                transactionId: widget.transactionId,
                                username: widget.username,
                                invoiceType: _purchase ? 'Purchase' : 'Sale',
                              ),
                            ),
                          ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.all(AppRadius.lg),
                      side: const BorderSide(
                        color: AppColors.gold,
                        width: 1.4,
                      ),
                    ),
                  ),
                  icon: const Icon(
                    Icons.receipt_long_rounded,
                    size: 19,
                    color: AppColors.gold,
                  ),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'فتح الفاتورة',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final order = _order!;
    final maxPeriod = _items.fold<int>(
      0,
      (int max, Map<String, dynamic> item) =>
          _int(item['Period']) > max ? _int(item['Period']) : max,
    );
    final alternatives = _items
        .where((Map<String, dynamic> item) =>
            item['SelectedAlternativeID'] != null)
        .length;
    return RefreshIndicator(
      color: AppColors.gold,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: <Widget>[
          _hero(order),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              Expanded(
                child: _statTile(
                  'عدد البنود',
                  '${_items.length}',
                  Icons.inventory_2_rounded,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _statTile(
                  'أكبر مدة',
                  '$maxPeriod يوم',
                  Icons.schedule_rounded,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _statTile(
                  'بدائل مختارة',
                  '$alternatives',
                  Icons.tune_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _summary(order),
          const SizedBox(height: AppSpacing.lg),
          const AppSectionHeader(
            title: 'بنود الأمر',
            icon: Icons.inventory_2_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          if (_items.isEmpty)
            AppCard(
              color: _whiteCard,
              padding: const EdgeInsets.all(AppSpacing.lg),
              radius: AppRadius.xxl,
              child: Text(
                'لا توجد بنود في هذا الأمر',
                style: TextStyle(fontSize: 12.5, color: _secondaryTextColor),
              ),
            )
          else
            ..._items.asMap().entries.map<Widget>((entry) {
              return _itemCard(entry.value, entry.key);
            }),
        ],
      ),
    );
  }

  Widget _hero(Map<String, dynamic> order) {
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
                    Text(
                      _purchase ? 'أمر توريد' : 'أمر تشغيل فاتورة',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${order['ReferenceNumber'] ?? '#${widget.transactionId}'}',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: AppColors.gold,
                          height: 1.15,
                        ),
                      ),
                    ),
                    Text(
                      '${order['PartyName'] ?? ''}',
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
                  children: <Widget>[
                    Text(
                      '${_items.length}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'بند',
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
                      icon: Icons.event_available_rounded,
                      label: 'موعد التسليم',
                      value: _arabicDate(order['DueDate']),
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: _delivered
                          ? Icons.check_circle_rounded
                          : Icons.pending_actions_rounded,
                      label: 'حالة التسليم',
                      value: _delivered ? 'تم التسليم' : 'غير مسلّم',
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

  /// بلاطة إحصاء نافي بحد ذهبي بلغة المرجع.
  Widget _statTile(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.gold, width: 1.4),
      ),
      child: Column(
        children: <Widget>[
          Icon(icon, color: AppColors.gold, size: 20),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: AppColors.gold,
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(Map<String, dynamic> order) {
    final linked = '${order['LinkedCustomerName'] ?? ''}'.trim();
    final employee = '${order['EmpName'] ?? ''}'.trim();
    return AppCard(
      color: _whiteCard,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'بيانات الأمر',
            icon: Icons.assignment_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          _infoGrid(<(String, String)>[
            (
              _purchase ? 'المورد' : 'العميل',
              '${order['PartyName'] ?? '—'}',
            ),
            ('الهاتف', '${order['Phone'] ?? '—'}'),
            (
              _purchase ? 'العميل المرتبط' : 'الموظف',
              _purchase
                  ? (linked.isNotEmpty
                      ? linked
                      : (employee.isEmpty ? '—' : employee))
                  : (employee.isEmpty ? '—' : employee),
            ),
            ('المخزن', '${order['WarehouseName'] ?? '—'}'),
            ('تاريخ الفاتورة', _arabicDate(order['TransactionDate'])),
            ('موعد التسليم', _arabicDate(order['DueDate'])),
          ]),
        ],
      ),
    );
  }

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

  Widget _itemCard(Map<String, dynamic> item, int index) {
    final imageUrl = _imageUrl(item);
    final hasAlternative = item['SelectedAlternativeID'] != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
      color: _whiteCard,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: Column(
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              InkWell(
                onTap: imageUrl == null
                    ? null
                    : () => _previewImage(imageUrl, '${item['ProductName']}'),
                child: Container(
                  width: 82,
                  height: 82,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: _isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : AppPalette.slate50,
                    borderRadius: AppRadius.all(AppRadius.md),
                    border: Border.all(color: AppColors.divider(_isDark)),
                  ),
                  child: imageUrl == null
                      ? const Icon(Icons.inventory_2_outlined)
                      : Image.network(
                          imageUrl,
                          headers: _imageHeaders(imageUrl),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.inventory_2_outlined),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '${item['ProductName'] ?? ''}',
                            style: TextStyle(
                              color: _textColor,
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.navy,
                            borderRadius: AppRadius.all(AppRadius.pill),
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: Text(
                            '#${item['ProductID']}',
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: <Widget>[
                        _badge(_tier('${item['PricingTier']}'), AppColors.info),
                        _badge(
                          hasAlternative ? 'بديل مختار' : 'الأصلي الحالي',
                          hasAlternative ? AppColors.success : AppColors.neutral,
                        ),
                        _badge('${_num(item['Quantity'])} قطعة', AppStatus.editPending),
                        if (_int(item['Period']) > 0)
                          _badge('${_int(item['Period'])} يوم', AppColors.warning),
                      ],
                    ),
                    if (hasAlternative &&
                        '${item['AlternativeName'] ?? ''}'
                            .isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        'المواصفة: ${item['AlternativeName']}',
                        style: const TextStyle(
                          color: AppColors.success,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _noteBox(
              'وصف البند', '${item['ProductDescription'] ?? 'لا يوجد وصف.'}'),
          const SizedBox(height: 7),
          _noteBox(
            'ملاحظات التصنيع',
            '${item['ManufacturingDescription'] ?? 'لا توجد ملاحظات تصنيع.'}',
          ),
          if ('${item['Notes'] ?? ''}'.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 7),
            _noteBox('ملاحظات البند', '${item['Notes']}'),
          ],
          if (item['PdfPath'] != null || item['HasOldPdf'] == true) ...<Widget>[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _openProductPdf(item),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _textColor,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.all(AppRadius.md),
                  ),
                ),
                icon: const Icon(
                  Icons.picture_as_pdf_rounded,
                  color: AppColors.error,
                ),
                label: const Text(
                  'فتح PDF المنتج',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      ),
    );
  }

  String? _imageUrl(Map<String, dynamic> item) {
    final alt = '${item['AlternativeImagePath'] ?? ''}'.trim();
    if (alt.isNotEmpty) {
      if (alt.startsWith('http')) return alt;
      return '$baseUrl${alt.startsWith('/') ? '' : '/'}$alt';
    }
    final imageId = _int(item['MainImageId']);
    return imageId > 0 ? '$baseUrl/api/product-image-by-id/$imageId' : null;
  }

  /// ترويسات تحميل الصورة حسب مصدرها: التوكن يُرفق فقط عندما يكون
  /// الرابط تابعًا لقاعدة الـ API نفسها؛ الروابط الخارجية المطلقة
  /// (مسارات بدائل من بيانات خارجية) تُحمَّل بلا توكن أبدًا.
  Map<String, String>? _imageHeaders(String url) =>
      url.startsWith(baseUrl) ? SessionService.instance.authHeaders : null;

  Widget _noteBox(String title, String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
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
            title,
            style: const TextStyle(
              color: AppColors.goldDark,
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            text,
            style: TextStyle(
              color: _textColor,
              fontSize: 12.5,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String label, Color color) {
    return StatusBadge(label: label, color: color);
  }

  String _tier(String value) {
    return switch (value) {
      'CClass' => 'ستاندرد',
      'Elite' => 'إيليت',
      _ => 'بريميوم',
    };
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    return date == null ? '—' : DateFormat('yyyy/MM/dd').format(date.toLocal());
  }

  Future<void> _previewImage(String url, String title) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (BuildContext context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        title,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
              Expanded(
                child: InteractiveViewer(
                  child: Center(
                    child: Image.network(
                      url,
                      headers: _imageHeaders(url),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openProductPdf(Map<String, dynamic> item) async {
    final productId = _int(item['ProductID']);
    final path = '${item['PdfPath'] ?? ''}'.trim();
    final uri = path.isNotEmpty
        ? Uri.parse(path.startsWith('http')
            ? path
            : '$baseUrl${path.startsWith('/') ? '' : '/'}$path')
        : Uri.parse('$baseUrl/api/products/$productId/pdf');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _sharePdf() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final purchase = '${_order?['TransactionType']}' == 'Purchase';
      final documentName = purchase ? 'أمر توريد' : 'أمر تشغيل';
      final file = await _buildPdf();
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: 'application/pdf')],
          subject: '$documentName ${_order?['ReferenceNumber'] ?? ''}',
          text:
              '$documentName ${_order?['ReferenceNumber'] ?? ''} - ${_order?['PartyName'] ?? ''}',
        ),
      );
    } catch (error) {
      if (mounted) _message('تعذر إنشاء أمر التشغيل: $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<File> _buildPdf() async {
    final purchase = '${_order?['TransactionType']}' == 'Purchase';
    final regularData = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
    final logoData = await rootBundle.load('assets/images/logo.png');
    final regular = pw.Font.ttf(regularData);
    final bold = pw.Font.ttf(boldData);
    final logo = pw.MemoryImage(logoData.buffer.asUint8List());
    final imageMap = <int, pw.MemoryImage>{};
    for (final item in _items) {
      final url = _imageUrl(item);
      if (url == null) continue;
      try {
        final response = await http.get(
          Uri.parse(url),
          headers: _imageHeaders(url),
        );
        if (response.statusCode == 200) {
          imageMap[_int(item['ProductID'])] =
              pw.MemoryImage(response.bodyBytes);
        }
      } catch (_) {}
    }
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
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
                    pw.Text('COCOBOLO',
                        style: pw.TextStyle(font: bold, fontSize: 15)),
                  ],
                ),
                pw.Column(
                  children: <pw.Widget>[
                    pw.Text(
                      purchase ? 'أمر توريد المصنع' : 'أمر تشغيل الفاتورة',
                      style: pw.TextStyle(
                        font: bold,
                        fontSize: 17,
                        color: const PdfColor.fromInt(0xFF1E3A8A),
                      ),
                    ),
                    pw.Text(
                      '${_order?['ReferenceNumber'] ?? ''}',
                      style: pw.TextStyle(font: bold, fontSize: 10),
                    ),
                  ],
                ),
                pw.Text(
                  _date(_order?['TransactionDate']),
                  style: pw.TextStyle(font: regular, fontSize: 8),
                ),
              ],
            ),
            pw.Divider(color: const PdfColor.fromInt(0xFF0F172A)),
          ],
        ),
        build: (_) => <pw.Widget>[
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFFF8FAFC),
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                pw.Text(
                  '${purchase ? 'المورد' : 'العميل'}: ${_order?['PartyName'] ?? ''}',
                ),
                pw.Text(
                  '${purchase ? 'العميل المرتبط' : 'الموظف'}: ${_order?['EmpName'] ?? '—'}',
                ),
                pw.Text('التسليم المتوقع: ${_date(_order?['DueDate'])}'),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          ..._items.asMap().entries.map<pw.Widget>((entry) {
            final item = entry.value;
            final productId = _int(item['ProductID']);
            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 10),
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  pw.Container(
                    width: 80,
                    height: 80,
                    alignment: pw.Alignment.center,
                    color: PdfColors.grey100,
                    child: imageMap[productId] == null
                        ? pw.Text('بدون صورة',
                            style: pw.TextStyle(font: regular, fontSize: 7))
                        : pw.Image(imageMap[productId]!, fit: pw.BoxFit.cover),
                  ),
                  pw.SizedBox(width: 10),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: <pw.Widget>[
                        pw.Text(
                          '${entry.key + 1}. ${item['ProductName'] ?? ''}',
                          style: pw.TextStyle(font: bold, fontSize: 11),
                        ),
                        pw.Text(
                          'الكود: #$productId | الكمية: ${_num(item['Quantity'])} | الباقة: ${_tier('${item['PricingTier']}')}',
                          style: pw.TextStyle(font: regular, fontSize: 7.5),
                        ),
                        if (item['SelectedAlternativeID'] != null)
                          pw.Text(
                            'المواصفة المختارة: ${item['AlternativeName'] ?? ''}',
                            style: pw.TextStyle(
                              font: bold,
                              fontSize: 7.5,
                              color: PdfColors.green700,
                            ),
                          ),
                        pw.SizedBox(height: 5),
                        pw.Text(
                          'وصف البند: ${item['ProductDescription'] ?? 'لا يوجد وصف.'}',
                          style: pw.TextStyle(font: regular, fontSize: 7.5),
                        ),
                        pw.Text(
                          'ملاحظات التصنيع: ${item['ManufacturingDescription'] ?? 'لا توجد ملاحظات.'}',
                          style: pw.TextStyle(font: regular, fontSize: 7.5),
                        ),
                        if ('${item['Notes'] ?? ''}'.trim().isNotEmpty)
                          pw.Text(
                            'ملاحظات البند: ${item['Notes']}',
                            style: pw.TextStyle(font: regular, fontSize: 7.5),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
    final directory = await getApplicationDocumentsDirectory();
    final reference = '${_order?['ReferenceNumber'] ?? widget.transactionId}'
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    final file = File('${directory.path}/Job_Order_$reference.pdf');
    await file.writeAsBytes(await document.save(), flush: true);
    return file;
  }

  void _message(String text, {bool error = false}) {
    AppSnackbar.show(context, text, type: AppSnackbar.typeFor(error ? AppColors.error : AppColors.success), backgroundColor: error ? AppColors.error : AppColors.success);
  }
}
