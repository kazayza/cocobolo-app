import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_order_module_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'job_order_sheet_epub.dart';
import 'job_order_sheet_pdf.dart';
import 'job_order_sheet_picker_screen.dart';
import '../job_spec/job_spec_file_screen.dart';
import '../manufacturing/manufacturing_plans_screen.dart';

/// ورقة أمر التشغيل — مرآة الويب: غلاف/فهرس أولًا، ثم كل منتج
/// بأقسامه كاملة (مواصفات وتفاصيل ورسم 2D وتصميم مصنع) قبل
/// المنتج التالي، وصفحة اعتماد أخيرة بنصها الحرفي. تنقّل
/// بالأقسام مع عدّاد، وطباعة ومشاركة PDF. بلا أسعار ولا تكاليف.
class JobOrderSheetScreen extends StatefulWidget {
  /// فاتورة الورقة، أو null عند اختيار منتجات بلا ربط إلزامي
  /// بفاتورة (بوابة الورقة نفسها، والبائع لعملائه — بند بيومى 3).
  final int? invoiceId;

  /// اختيارات المنتجات الحرة: كل اختيار منتج ومعه بند فاتورته
  /// إن جاء منها، والخادم يعيد قراءة السياق بنفسه.
  final List<Map<String, dynamic>>? selections;
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const JobOrderSheetScreen({
    super.key,
    required this.invoiceId,
    this.selections,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<JobOrderSheetScreen> createState() => _JobOrderSheetScreenState();
}

class _JobOrderSheetScreenState extends State<JobOrderSheetScreen> {
  final JobOrderModuleService _service = JobOrderModuleService();
  final ScrollController _scrollController = ScrollController();

  Map<String, dynamic> _data = {};
  bool _loading = true;
  String? _error;
  bool _busy = false;
  int _section = 0;
  bool _bookView = true;
  bool _savingEpub = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;
  bool get _isSelection =>
      widget.selections != null || mBool(_data['isSelection']);
  Map<String, dynamic> get _invoice => mMap(_data['invoice']);
  Map<String, dynamic> get _customer => mMap(_data['customer']);
  Map<String, dynamic> get _people => mMap(_data['people']);
  List<Map<String, dynamic>> get _products => mList(_data['products']);

  /// الأقسام: الفهرس، ثم أربعة لكل منتج، ثم الاعتماد.
  int get _sectionCount => 1 + _products.length * 4 + 1;

  String _sectionLabel(int index) {
    if (index == 0) return 'الفهرس';
    if (index == _sectionCount - 1) return 'الاعتماد';
    final product = _products[(index - 1) ~/ 4];
    const kinds = ['المواصفات', 'التفاصيل', 'رسم 2D', 'تصميم مصنع'];
    return '${mStr(product['name'])} · ${kinds[(index - 1) % 4]}';
  }

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = widget.selections != null
          ? await _service.getSheetSelection(widget.selections!)
          : await _service.getSheet(widget.invoiceId!);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        _section = 0;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _goSection(int index) {
    final target = index.clamp(0, _sectionCount - 1);
    setState(() => _section = target);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  Future<void> _export(bool share) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final pdf = JobOrderSheetPdf(_data);
      if (share) {
        await pdf.sharePdf();
      } else {
        await pdf.printPdf();
      }
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

  Widget _imageBox(String url, String emptyText, {double height = 190}) {
    final isDark = _isDark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        height: height,
        width: double.infinity,
        color: AppColors.classicInner(isDark),
        child: url.isEmpty
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.image_not_supported_rounded,
                    color: AppColors.classicHint(isDark),
                    size: 32,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    emptyText,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.classicHint(isDark),
                        ),
                  ),
                ],
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                headers: JobOrderModuleService.imageHeaders,
                errorBuilder: (_, __, ___) => Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.broken_image_rounded,
                      color: AppColors.classicHint(isDark),
                      size: 32,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      emptyText,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.classicHint(isDark),
                          ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _signatures(bool isDark, {bool approval = false}) {
    Widget slot(String label, String name, {bool sign = true}) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11.5,
                  ),
            ),
            const SizedBox(height: 3),
            Text(
              name.isEmpty ? '—' : name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
            ),
            if (sign) ...[
              const SizedBox(height: 30),
              Container(height: 1, color: AppColors.gold),
              const SizedBox(height: 4),
              Text(
                'التوقيع',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.classicHint(isDark),
                      fontSize: 11,
                    ),
              ),
            ],
          ],
        ),
      );
    }

    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (approval) ...[
            slot('العميل', mStr(_customer['name'])),
            const SizedBox(width: 12),
          ],
          slot('مهندس التصميم', mStr(_people['designName'])),
          const SizedBox(width: 12),
          // مهندس التنفيذ اسمه فقط، بلا خانة توقيع كما في الويب
          slot('مهندس التنفيذ', mStr(_people['executionName']), sign: false),
          const SizedBox(width: 12),
          slot('موظف المبيعات', mStr(_people['salesName'])),
        ],
      ),
    );
  }

  List<Widget> _cover(bool isDark) {
    final widgets = <Widget>[
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionHeader(
              title: 'فهرس أمر التشغيل',
              subtitle: '${_products.length} منتج',
              icon: Icons.menu_book_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: 8),
            if (_isSelection)
              mInfoLine(context, isDark, 'نوع الورقة', 'منتجات مختارة',
                  strong: true),
            if (mStr(_invoice['invoiceNumber']).isNotEmpty)
              mInfoLine(context, isDark, 'رقم الفاتورة',
                  mStr(_invoice['invoiceNumber']), strong: true),
            if (mStr(_customer['name']).isNotEmpty)
              mInfoLine(context, isDark, 'العميل', mStr(_customer['name'])),
            if (mStr(_invoice['approvalDate']).isNotEmpty)
              mInfoLine(context, isDark, 'تاريخ الاعتماد',
                  mDate(_invoice['approvalDate'])),
            if (mStr(_invoice['deliveryDate']).isNotEmpty)
              mInfoLine(context, isDark, 'تاريخ التسليم',
                  mDate(_invoice['deliveryDate']), strong: true),
            if (mStr(_customer['address']).isNotEmpty)
              mInfoLine(
                  context, isDark, 'العنوان', mStr(_customer['address'])),
            _phoneLine(isDark, mStr(_customer['phone'])),
            mInfoLine(context, isDark, 'مدة التصنيع',
                '${mInt(_invoice['manufacturingDays'])} يوم'),
          ],
        ),
      ),
      const SizedBox(height: 12),
    ];
    var page = 2;
    for (final product in _products) {
      final pieces = mList(product['pieces']);
      widgets.add(AppCard(
        onTap: () => _goSection(1 + (mInt(product['index']) - 1) * 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.gold),
                  ),
                  child: Center(
                    child: Text(
                      '${mInt(product['index'])}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.classicText(true),
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    mStr(product['name']),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                  ),
                ),
                StatusBadge(
                  label: mStr(product['componentsText']),
                  color: AppColors.classicGold(isDark),
                  small: true,
                ),
              ],
            ),
            const SizedBox(height: 8),
            mInfoLine(context, isDark, 'الكود', mStr(product['code'])),
            if (_isSelection &&
                mStr(product['customerName']).isNotEmpty)
              mInfoLine(context, isDark, 'العميل',
                  mStr(product['customerName'])),
            if (_isSelection)
              _phoneLine(isDark, mStr(product['customerPhone'])),
            if (_isSelection &&
                mStr(product['invoiceNumber']).isNotEmpty)
              mInfoLine(context, isDark, 'رقم الفاتورة',
                  mStr(product['invoiceNumber'])),
            if (_isSelection && mStr(product['invoiceNumber']).isEmpty)
              mInfoLine(context, isDark, 'الفاتورة', 'بدون فاتورة'),
            mInfoLine(context, isDark, 'الكمية',
                mStr(product['quantityText'])),
            mInfoLine(context, isDark, 'الصفحات', '$page - ${page + 3}'),
            for (final piece in pieces)
              mInfoLine(
                context,
                isDark,
                mStr(piece['name']),
                [
                  '× ${mStr(piece['quantityText'])}',
                  mStr(piece['size']),
                ].where((s) => s.trim().isNotEmpty).join(' · '),
              ),
          ],
        ),
      ));
      widgets.add(const SizedBox(height: 10));
      page += 4;
    }
    widgets.add(AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'صفحات الورقة',
            icon: Icons.list_alt_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'الفهرس', 'صفحة 1'),
          for (final product in _products)
            mInfoLine(context, isDark, mStr(product['name']),
                'مواصفات وتفاصيل ورسم 2D وتصميم مصنع'),
          mInfoLine(context, isDark, 'الاعتماد', 'الصفحة الأخيرة'),
        ],
      ),
    ));
    widgets.add(const SizedBox(height: 12));
    widgets.add(_signatures(isDark));
    return widgets;
  }

  List<Widget> _productSpec(bool isDark, Map<String, dynamic> product) {
    final pieces = mList(product['pieces']);
    return [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionHeader(
              title:
                  '${mInt(product['index'])}. ${mStr(product['name'])}',
              subtitle: [
                mStr(product['code']),
                'الكمية ${mStr(product['quantityText'])}',
                if (_isSelection)
                  mStr(product['invoiceNumber']).isEmpty
                      ? 'بدون فاتورة'
                      : mStr(product['invoiceNumber'])
                else
                  mStr(_invoice['invoiceNumber']),
                if (!_isSelection &&
                    mStr(_invoice['deliveryDate']).isNotEmpty)
                  'التسليم ${mDate(_invoice['deliveryDate'])}',
              ].where((part) => part.trim().isNotEmpty).join(' · '),
              icon: Icons.chair_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            if (_isSelection) ...[
              const SizedBox(height: 4),
              if (mStr(product['customerName']).isNotEmpty)
                mInfoLine(context, isDark, 'العميل',
                    mStr(product['customerName'])),
              _phoneLine(isDark, mStr(product['customerPhone'])),
              mInfoLine(
                context,
                isDark,
                'رقم الفاتورة',
                mStr(product['invoiceNumber']).isEmpty
                    ? 'بدون فاتورة'
                    : mStr(product['invoiceNumber']),
              ),
            ],
            const SizedBox(height: 12),
            // صورة 3D الحية لهذا البند أولًا (جاهزة تكفي أو
            // معتمدة)، وصورة الكتالوج اقتراح معنون حتى
            // تُتبنى على البند.
            _imageBox(
              JobOrderModuleService.model3DUrl(
                        product['model3D'] ?? product['approvedThreeD'],
                      ).isNotEmpty
                  ? JobOrderModuleService.model3DUrl(
                      product['model3D'] ?? product['approvedThreeD'],
                    )
                  : JobOrderModuleService.productImageUrl(
                      product['heroImageId'],
                    ),
              'لا توجد صورة 3D لهذا البند',
              height: 230,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge(
                  label: (product['model3D'] ??
                              product['approvedThreeD']) !=
                          null
                      ? 'صورة 3D ${JobOrderModuleService.model3DStatusLabel(product['model3D'] ?? product['approvedThreeD'])}'
                      : product['heroImageId'] != null
                          ? 'اقتراح كتالوج — لم يُتبنَّ بعد'
                          : 'صورة 3D ناقصة',
                  color: (product['model3D'] ??
                              product['approvedThreeD']) !=
                          null
                      ? AppColors.classicSuccess(isDark)
                      : AppColors.classicWarning(isDark),
                  icon: (product['model3D'] ??
                              product['approvedThreeD']) !=
                          null
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  small: true,
                ),
                if (mBool(_gallerySummary['frozen']))
                  StatusBadge(
                    label: 'الصور مجمدة بعد موافقة العميل',
                    color: AppColors.classicWarning(isDark),
                    icon: Icons.lock_rounded,
                    small: true,
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionHeader(
              title: 'المكونات',
              subtitle: mStr(product['componentsText']),
              icon: Icons.extension_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: 8),
            if (pieces.isEmpty)
              Text(
                'بدون مكونات',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText2(isDark),
                    ),
              ),
            for (final piece in pieces) ...[
              Text(
                '${mStr(piece['name'])} × ${mStr(piece['quantityText'])}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontWeight: FontWeight.w800,
                    ),
              ),
              mInfoLine(context, isDark, 'المقاس', mStr(piece['size'])),
              mInfoLine(
                  context, isDark, 'المتغيرات', mStr(piece['variables'])),
              mInfoLine(
                  context, isDark, 'الاستبعادات', mStr(piece['exclusions'])),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
      if (mStr(product['manufacturingDescription']).isNotEmpty) ...[
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSectionHeader(
                title: 'ملاحظات التصنيع',
                icon: Icons.precision_manufacturing_rounded,
                accent: AppColors.classicGold(isDark),
              ),
              const SizedBox(height: 8),
              Text(
                mStr(product['manufacturingDescription']),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      height: 1.7,
                    ),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  List<Widget> _productDetails(bool isDark, Map<String, dynamic> product) {
    final widgets = <Widget>[
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionHeader(
              title: 'بيانات المنتج',
              subtitle: mStr(product['name']),
              icon: Icons.info_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: 8),
            Text(
              mStr(product['description'], 'لا يوجد وصف.'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    height: 1.7,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              mStr(product['manufacturingDescription'],
                  'لا توجد ملاحظات تصنيع'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.7,
                  ),
            ),
          ],
        ),
      ),
    ];
    final variables = mList(product['variableRows']);
    if (variables.isNotEmpty) {
      widgets.add(const SizedBox(height: 12));
      widgets.add(AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionHeader(
              title: 'المواصفات والمتغيرات',
              icon: Icons.tune_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: 8),
            for (final variable in variables) ...[
              mInfoLine(context, isDark, mStr(variable['label']),
                  mStr(variable['value'])),
              if (mStr(variable['imagePath']).isNotEmpty) ...[
                const SizedBox(height: 6),
                _imageBox(
                  JobOrderModuleService.imageUrl(variable['imagePath']),
                  '',
                  height: 140,
                ),
                const SizedBox(height: 8),
              ],
            ],
          ],
        ),
      ));
    }
    final pieces = mList(product['pieces']);
    if (pieces.isNotEmpty) {
      widgets.add(const SizedBox(height: 16));
      widgets.add(AppSectionHeader(
        title: 'القطع',
        icon: Icons.extension_rounded,
        accent: AppColors.classicGold(isDark),
      ));
      widgets.add(const SizedBox(height: 10));
      for (final piece in pieces) {
        final finalImages = ((piece['finalImages'] as List?) ?? const [])
            .map((path) => path.toString())
            .toList();
        widgets.add(AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${mStr(piece['name'])} × ${mStr(piece['quantityText'])}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
              ),
              const SizedBox(height: 6),
              mInfoLine(context, isDark, 'المنتج المرتبط',
                  mStr(piece['linkedProductName'])),
              mInfoLine(context, isDark, 'المقاس', mStr(piece['size'])),
              mInfoLine(
                  context, isDark, 'المتغيرات', mStr(piece['variables'])),
              mInfoLine(
                  context, isDark, 'الاستبعادات', mStr(piece['exclusions'])),
              mInfoLine(context, isDark, 'ملاحظة المواصفات',
                  mStr(piece['specNote'])),
              for (final variable in mList(piece['variableRows']))
                if (mStr(variable['imagePath']).isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _imageBox(
                    JobOrderModuleService.imageUrl(variable['imagePath']),
                    '',
                    height: 130,
                  ),
                ],
              for (final path in finalImages) ...[
                const SizedBox(height: 8),
                _imageBox(
                  JobOrderModuleService.imageUrl(path),
                  '',
                  height: 170,
                ),
              ],
            ],
          ),
        ));
        widgets.add(const SizedBox(height: 10));
      }
    }
    final alternatives = mList(product['alternatives']);
    if (alternatives.isNotEmpty) {
      widgets.add(const SizedBox(height: 6));
      widgets.add(AppSectionHeader(
        title: 'بدائل المصنع',
        icon: Icons.swap_horiz_rounded,
        accent: AppColors.classicGold(isDark),
      ));
      widgets.add(const SizedBox(height: 10));
      for (final alternative in alternatives) {
        widgets.add(AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      mStr(alternative['name']),
                      style:
                          Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: AppColors.classicText(isDark),
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                    ),
                  ),
                  mStatusBadge(isDark, alternative['statusText']),
                ],
              ),
              const SizedBox(height: 6),
              mInfoLine(
                  context, isDark, 'الملخص', mStr(alternative['summary'])),
              mInfoLine(context, isDark, 'التصنيع',
                  mStr(alternative['manufacturing'])),
              mInfoLine(
                context,
                isDark,
                'المدة',
                alternative['periodDays'] == null
                    ? ''
                    : '${mInt(alternative['periodDays'])} يوم',
              ),
              mInfoLine(context, isDark, 'المتغيرات',
                  mStr(alternative['variables'])),
              for (final image in mList(alternative['images'])) ...[
                const SizedBox(height: 8),
                _imageBox(
                  JobOrderModuleService.imageUrl(image['path']),
                  mStr(image['caption']),
                  height: 170,
                ),
              ],
            ],
          ),
        ));
        widgets.add(const SizedBox(height: 10));
      }
    }
    final inquiries = mList(product['inquiries']);
    if (inquiries.isNotEmpty) {
      widgets.add(AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionHeader(
              title: 'الاستفسارات',
              icon: Icons.help_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: 8),
            for (final inquiry in inquiries) ...[
              Text(
                '${mStr(inquiry['target'])} · ${mStr(inquiry['side'])} · ${mStr(inquiry['by'])}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.classicText2(isDark),
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 3),
              Text(
                mStr(inquiry['text']),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      height: 1.7,
                    ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ));
    }
    return widgets;
  }

  List<Widget> _pieceImages(
    bool isDark,
    Map<String, dynamic> product, {
    required String title,
    required String emptyText,
    required String key,
  }) {
    final pieces = mList(product['pieces']);
    final widgets = <Widget>[
      AppSectionHeader(
        title: '$title — ${mStr(product['name'])}',
        icon: Icons.architecture_rounded,
        accent: AppColors.classicGold(isDark),
      ),
      const SizedBox(height: 10),
    ];
    if (product['missingSize'] == true && key == 'drawingImages') {
      widgets.add(AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.classicError(isDark),
                ),
                const SizedBox(width: 8),
                Text(
                  'تنبيه مقاس',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.classicError(isDark),
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'قطعة بلا مقاس في ملف العميل — راجع مهندس التنفيذ قبل التنفيذ',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    height: 1.7,
                  ),
            ),
          ],
        ),
      ));
      widgets.add(const SizedBox(height: 12));
    }
    if (pieces.isEmpty) {
      widgets.add(AppEmpty(message: emptyText, icon: Icons.architecture_rounded));
    }
    for (final piece in pieces) {
      final paths = ((piece[key] as List?) ?? const [])
          .map((path) => path.toString())
          .toList();
      widgets.add(AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${mStr(piece['name'])} × ${mStr(piece['quantityText'])}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
            ),
            const SizedBox(height: 6),
            mInfoLine(context, isDark, 'المقاس', mStr(piece['size'])),
            mInfoLine(context, isDark, 'المتغيرات', mStr(piece['variables'])),
            const SizedBox(height: 10),
            if (paths.isEmpty)
              _imageBox('', emptyText, height: 160)
            else
              for (final path in paths) ...[
                _imageBox(
                  JobOrderModuleService.imageUrl(path),
                  emptyText,
                  height: 210,
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ));
      widgets.add(const SizedBox(height: 10));
    }
    return widgets;
  }

  List<Widget> _approval(bool isDark) {
    final texts = ((_data['approvalTexts'] as List?) ?? const [])
        .map((text) => text.toString())
        .toList();
    return [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionHeader(
              title: 'اعتماد أمر التشغيل',
              icon: Icons.verified_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: 8),
            if (mStr(_customer['name']).isNotEmpty)
              mInfoLine(context, isDark, 'العميل', mStr(_customer['name']),
                  strong: true),
            if (_isSelection)
              mInfoLine(context, isDark, 'نوع الورقة', 'منتجات مختارة'),
            if (mStr(_customer['receiveAddress']).isNotEmpty)
              mInfoLine(context, isDark, 'عنوان الاستلام',
                  mStr(_customer['receiveAddress'])),
            if (mStr(_invoice['deliveryDate']).isNotEmpty)
              mInfoLine(context, isDark, 'تاريخ التسليم',
                  mDate(_invoice['deliveryDate']), strong: true),
          ],
        ),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionHeader(
              title: 'الشروط',
              icon: Icons.gavel_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            for (final text in texts) ...[
              const SizedBox(height: 10),
              Text(
                text,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontWeight: FontWeight.w700,
                      height: 1.9,
                      fontSize: 15,
                    ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      _signatures(isDark, approval: true),
      const SizedBox(height: 14),
      Text(
        'تاريخ الاعتماد:........ /........ /........',
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: AppColors.classicText(isDark),
              fontWeight: FontWeight.w700,
            ),
      ),
    ];
  }

  List<Widget> _sectionBody(bool isDark) => _sectionBodyAt(isDark, _section);

  List<Widget> _sectionBodyAt(bool isDark, int section) {
    if (section == 0) return _cover(isDark);
    if (section == _sectionCount - 1) return _approval(isDark);
    final product = _products[(section - 1) ~/ 4];
    switch ((section - 1) % 4) {
      case 0:
        return _productSpec(isDark, product);
      case 1:
        return _productDetails(isDark, product);
      case 2:
        return _pieceImages(
          isDark,
          product,
          title: 'رسم 2D',
          emptyText: 'لا يوجد رسم 2D مرفق لهذه القطعة',
          key: 'drawingImages',
        );
      default:
        return _pieceImages(
          isDark,
          product,
          title: 'تصميم مصنع',
          emptyText: 'لا يوجد تصميم مصنع مرفق لهذه القطعة',
          key: 'manufacturingImages',
        );
    }
  }

  Map<String, dynamic> get _review => mMap(_data['review']);
  Map<String, dynamic> get _gallerySummary =>
      mMap(_data['gallerySummary']);
  Map<String, dynamic> get _links => mMap(_data['links']);
  Map<String, dynamic> get _sheetPermissions =>
      mMap(_data['permissions']);

  Widget _extrasCard(bool isDark) {
    final review = _review;
    final gallery = _gallerySummary;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'المطلوب الآن والمسؤول',
            icon: Icons.assignment_turned_in_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'المطلوب الآن',
              mStr(review['requiredNow'], 'لا مراجعة تنفيذ لهذه الورقة')),
          mInfoLine(context, isDark, 'المسؤول', mStr(review['responsible'])),
          if (mStr(review['stageText']).isNotEmpty)
            mInfoLine(context, isDark, 'مرحلة المراجعة',
                '${mStr(review['stageText'])} · '
                'الجولة ${mInt(review['round'])}'),
          mInfoLine(
            context,
            isDark,
            'الصور الجاهزة',
            gallery.isEmpty
                ? 'غير متاحة لورقة منتجات دون فاتورة'
                : '${mInt(gallery['readyCount'])} من '
                    '${mInt(gallery['requiredCount'])}'
                    '${mInt(gallery['missingCount']) > 0 ? ' · ناقص ${mInt(gallery['missingCount'])}' : ' · المطلوب مكتمل'}'
                    '${mBool(gallery['frozen']) ? ' · الصور مجمدة بعد موافقة العميل' : ''}',
          ),
        ],
      ),
    );
  }

  Widget _actionsBar(bool isDark) {
    final partyId = mInt(_links['partyId']);
    final partyInvoices = mList(_data['partyInvoices']);
    final canSelect = mBool(_sheetPermissions['canSelectSheetProducts']);
    final hasPlan = mBool(_links['hasProductionPlan']);
    Widget chip(String label, IconData icon, VoidCallback onTap) =>
        SizedBox(
          width: 210,
          child: MActionButton(
            label: label,
            icon: icon,
            color: AppColors.classicGold(isDark),
            onTap: onTap,
          ),
        );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip('طباعة', Icons.print_rounded, () => _export(false)),
        chip('مشاركة PDF', Icons.share_rounded, () => _export(true)),
        chip(
          _savingEpub ? 'جارٍ الحفظ…' : 'حفظ كتاب إلكتروني EPUB',
          Icons.menu_book_rounded,
          _savingEpub ? () {} : _saveEpub,
        ),
        chip(
          _bookView ? 'القائمة الكاملة' : 'عرض الكتاب',
          _bookView ? Icons.view_list_rounded : Icons.menu_book_rounded,
          () => setState(() => _bookView = !_bookView),
        ),
        if (_isSelection && canSelect)
          chip('تعديل الاختيار', Icons.edit_note_rounded, _editSelection),
        if (partyInvoices.length > 1)
          chip('اختيار فاتورة أخرى', Icons.receipt_long_rounded,
              () => _pickInvoice(partyInvoices)),
        if (canSelect)
          chip('منتجات دون فاتورة', Icons.chair_rounded, _openPicker),
        if (partyId > 0)
          chip('الجوب أوردر', Icons.folder_open_rounded, () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => JobSpecFileScreen(
                  userId: widget.userId,
                  username: widget.username,
                  partyId: partyId,
                ),
              ),
            );
          }),
        if (hasPlan)
          chip('خطة الإنتاج', Icons.precision_manufacturing_rounded, () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ManufacturingPlansScreen(
                  userId: widget.userId,
                  username: widget.username,
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _pickInvoice(
      List<Map<String, dynamic>> partyInvoices) async {
    final chosen = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('اختيار فاتورة أخرى'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final invoice in partyInvoices)
                ListTile(
                  title: Text('فاتورة ${mStr(invoice['invoiceNumber'])}'),
                  subtitle: Text('${mDate(invoice['invoiceDate'])} · '
                      '${mInt(invoice['linesCount'])} بند'),
                  onTap: () => Navigator.pop(dialogContext, invoice),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JobOrderSheetScreen(
          invoiceId: mInt(chosen['invoiceId']),
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
  }

  void _openPicker() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JobOrderSheetPickerScreen(
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
  }

  void _editSelection() {
    final selections = widget.selections ?? const [];
    final initial = <Map<String, dynamic>>[
      for (var i = 0; i < _products.length; i++)
        {
          'productId': i < selections.length
              ? mInt(selections[i]['productId'])
              : mInt(_products[i]['productId']),
          'detailId': i < selections.length
              ? mInt(selections[i]['detailId'])
              : mInt(_products[i]['detailId']),
          'productName': mStr(_products[i]['name']),
          'code': mStr(_products[i]['code']),
          'invoiceNumber': mStr(_products[i]['invoiceNumber']),
          'partyName': mStr(_products[i]['customerName']),
          'partyPhone': mStr(_products[i]['customerPhone']),
        },
    ];
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JobOrderSheetPickerScreen(
          userId: widget.userId,
          username: widget.username,
          initialSelectedRows: initial,
        ),
      ),
    );
  }

  Future<void> _saveEpub() async {
    setState(() => _savingEpub = true);
    try {
      String esc(String v) => v
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;');
      final sections = <(String, String)>[];
      final images = <EpubImage>[];
      var seq = 0;
      Future<String> imageTag(String url) async {
        if (url.isEmpty || images.length >= 60) return '';
        final image = await _fetchEpubImage(url, seq++);
        if (image == null) return '';
        images.add(image);
        return '{{img:${image.id}}}';
      }

      final cover = StringBuffer()
        ..writeln('<h1>ورقة الجوب أوردر</h1>')
        ..writeln('<p>العميل: ${esc(mStr(_customer['name']))}</p>')
        ..writeln('<p>الهاتف: ${esc(mStr(_customer['phone']))}</p>');
      if (mStr(_invoice['invoiceNumber']).isNotEmpty) {
        cover.writeln(
            '<p>الفاتورة: ${esc(mStr(_invoice['invoiceNumber']))}</p>');
      }
      cover.writeln('<p class="muted">الورقة بلا أسعار ولا تكاليف.</p>');
      sections.add(('الغلاف', cover.toString()));

      for (final product in _products) {
        final body = StringBuffer()
          ..writeln('<h1>${esc(mStr(product['name'], 'منتج'))}</h1>')
          ..writeln('<p>الكود: ${esc(mStr(product['code']))} · '
              'الكمية: ${esc(mStr(product['quantityText']))}</p>')
          ..writeln('<p>${esc(mStr(product['description']))}</p>')
          ..writeln(
              '<p>${esc(mStr(product['manufacturingDescription']))}</p>');
        body.writeln(await imageTag(
            JobOrderModuleService.model3DUrl(
                product['model3D'] ?? product['approvedThreeD'])));
        for (final piece in mList(product['pieces'])) {
          body.writeln('<h2>${esc(mStr(piece['name']))} × '
              '${esc(mStr(piece['quantityText']))}</h2>');
          body.writeln('<p>المقاس: ${esc(mStr(piece['size']))}</p>');
          body.writeln('<p>${esc(mStr(piece['variables']))}</p>');
          body.writeln('<p>${esc(mStr(piece['specNote']))}</p>');
          for (final key in const [
            'drawingImages',
            'manufacturingImages',
            'finalImages',
          ]) {
            for (final path in ((piece[key] as List?) ?? const [])) {
              body.writeln(await imageTag(
                  JobOrderModuleService.imageUrl(path.toString())));
            }
          }
        }
        sections.add((mStr(product['name'], 'منتج'), body.toString()));
      }
      sections.add((
        'الاعتماد',
        '<h1>الاعتماد</h1>'
            '<p>المطلوب الآن: ${esc(mStr(_review['requiredNow']))}</p>'
            '<p>المسؤول: ${esc(mStr(_review['responsible']))}</p>'
            '<p>الصور الجاهزة: '
            '${mInt(_gallerySummary['readyCount'])} من '
            '${mInt(_gallerySummary['requiredCount'])}</p>',
      ));

      final bytes = buildSheetEpub(
        title: 'ورقة الجوب أوردر — ${mStr(_customer['name'])}',
        identifier:
            'urn:cocobolo:job-order-sheet:${widget.invoiceId ?? 'selection'}',
        sections: sections,
        images: images,
      );
      final dir = await getApplicationDocumentsDirectory();
      final path = await saveSheetEpub(
        dir.path,
        'job-order-sheet-${widget.invoiceId ?? 'selection'}.epub',
        bytes,
      );
      if (!mounted) return;
      mSnack(context, 'حُفظ الكتاب الإلكتروني EPUB: $path');
    } catch (e) {
      if (mounted) mSnack(context, 'تعذر حفظ EPUB: $e', error: true);
    } finally {
      if (mounted) setState(() => _savingEpub = false);
    }
  }

  Future<EpubImage?> _fetchEpubImage(String url, int seq) async {
    try {
      final response = await http
          .get(Uri.parse(url),
              headers: JobOrderModuleService.imageHeaders)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return null;
      }
      final type = response.headers['content-type'] ?? 'image/jpeg';
      final ext = type.contains('png')
          ? 'png'
          : type.contains('webp')
              ? 'webp'
              : 'jpg';
      return EpubImage(
        'img$seq',
        'img$seq.$ext',
        type.split(';').first.trim(),
        response.bodyBytes,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'ورقة الجوب أوردر',
        actions: [
          IconButton(
            icon: const Icon(Icons.print_rounded),
            tooltip: 'طباعة PDF',
            onPressed: _busy || _loading ? null : () => _export(false),
          ),
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: 'مشاركة PDF',
            onPressed: _busy || _loading ? null : () => _export(true),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: AppLoading(message: 'جارٍ تحميل ورقة الجوب أوردر…'),
            )
          : _error != null
              ? AppError(message: _error!, onRetry: _load)
              : Column(
                  children: [
                    Container(
                      color: AppColors.classicBg(isDark),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          mAnchor(
                            context,
                            icon: Icons.description_rounded,
                            title: _isSelection
                                ? 'أمر تشغيل · منتجات مختارة'
                                : 'أمر تشغيل ${mStr(_invoice['invoiceNumber'])}',
                            subtitle: [
                              mStr(_customer['name']),
                              mStr(_customer['address']),
                              if (_isSelection) '${_products.length} منتج',
                            ]
                                .where((part) => part.trim().isNotEmpty)
                                .join(' · '),
                            trailing: StatusBadge(
                              label: mStr(_invoice['deliveryDate']).isNotEmpty
                                  ? 'التسليم ${mDate(_invoice['deliveryDate'])}'
                                  : 'مدة التصنيع ${mInt(_invoice['manufacturingDays'])} يوم',
                              color: AppColors.gold,
                              small: true,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (var i = 0; i < _sectionCount; i++) ...[
                                  MChip(
                                    label: _sectionLabel(i),
                                    active: _section == i,
                                    onTap: () => _goSection(i),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        color: AppColors.classicGold(isDark),
                        onRefresh: _load,
                        child: ListView(
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          children: [
                            _extrasCard(isDark),
                            const SizedBox(height: 12),
                            _actionsBar(isDark),
                            const SizedBox(height: 12),
                            if (_bookView)
                              ..._sectionBody(isDark)
                            else
                              for (var i = 0; i < _sectionCount; i++) ...[
                                AppSectionHeader(
                                  title: _sectionLabel(i),
                                  icon: Icons.menu_book_rounded,
                                  accent: AppColors.classicGold(isDark),
                                ),
                                const SizedBox(height: 10),
                                ..._sectionBodyAt(isDark, i),
                                const SizedBox(height: 16),
                              ],
                          ],
                        ),
                      ),
                    ),
                    if (_bookView)
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      decoration: BoxDecoration(
                        color: AppColors.classicCard(isDark),
                        border: Border(
                          top: BorderSide(
                            color: AppColors.classicBorder(isDark),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: MActionButton(
                              label: 'السابق',
                              icon: Icons.arrow_forward_rounded,
                              color: AppColors.classicGold(isDark),
                              onTap: _section <= 0
                                  ? null
                                  : () => _goSection(_section - 1),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${_section + 1} من $_sectionCount',
                            style:
                                Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      color: AppColors.classicText(isDark),
                                      fontWeight: FontWeight.w900,
                                    ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: MActionButton(
                              label: 'التالي',
                              icon: Icons.arrow_back_rounded,
                              color: AppColors.classicGold(isDark),
                              onTap: _section >= _sectionCount - 1
                                  ? null
                                  : () => _goSection(_section + 1),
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
