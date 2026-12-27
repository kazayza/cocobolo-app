import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_order_module_service.dart';
import '../../services/job_spec_service.dart';
import '../../widgets/design_kit.dart';
import '../invoice/invoice_details_screen.dart';
import '../job_order/execution_order_detail_screen.dart';
import '../job_order/job_order_gallery_screen.dart';
import '../job_order/job_order_sheet_picker_screen.dart';
import '../job_order/job_order_sheet_screen.dart';
import '../manufacturing/manufacturing_common.dart';
import '../product_details_screen.dart';
import 'job_spec_alternative_screen.dart';
import 'job_spec_common.dart';
import 'job_spec_pricing_screen.dart';

/// ملف العميل في الجوب أوردر: بطاقات منتجاته بمرشحات التسعير
/// والفاتورة والتسليم كما في بلازور، وتفاصيل كل منتج (مواصفات
/// وقطع وبدائل وفواتير مرتبطة واستفسارات وسجل تغيرات).
/// لا أسعار على البطاقات لأي دور إطلاقًا.
class JobSpecFileScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? partyId;
  final int? productId;
  final int? focusProductId;

  /// لقطة ثابتة للاختبارات البصرية فقط (بلا شبكة).
  final Map<String, dynamic>? debugSnapshot;

  const JobSpecFileScreen({
    super.key,
    required this.userId,
    required this.username,
    this.partyId,
    this.productId,
    this.focusProductId,
    this.debugSnapshot,
  });

  @override
  State<JobSpecFileScreen> createState() => _JobSpecFileScreenState();
}

class _JobSpecFileScreenState extends State<JobSpecFileScreen> {
  final JobSpecService _service = JobSpecService();
  final JobOrderModuleService _module = JobOrderModuleService();
  final TextEditingController _reviewText = TextEditingController();
  Map<String, dynamic> _context = const {};
  Map<String, dynamic> _review = const {};
  int? _reviewInvoiceId;
  bool _reviewBusy = false;
  bool _affectsCost = false;
  final TextEditingController _search = TextEditingController();
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = const {};
  String _statusFilter = 'all';
  String _invoiceFilter = 'all';
  String _deliveryFilter = 'all';
  final Set<int> _expanded = {};
  int? _busyProduct;

  List<Map<String, dynamic>> get _products => mList(_data['cards']);
  Map<String, dynamic> get _customer => mMap(_data['party']);
  Map<String, dynamic> get _perms => mMap(_data['permissions']);
  bool get _canPrice => mBool(_perms['canPrice']);
  bool get _canProposeAlternative =>
      mBool(_perms['canProposeAlternative']);
  bool get _canSeeCost => mBool(_perms['canSeeCost']);
  bool get _canAsk => mBool(_perms['canAsk']);
  bool get _canAnswer => mBool(_perms['canAnswer']);
  bool get _canSeeOrderCosts =>
      _perms.containsKey('canSeeOrderCosts')
          ? mBool(_perms['canSeeOrderCosts'])
          : _canSeeCost;
  int get _partyId =>
      widget.partyId ?? mInt(_customer['partyId']);
  Map<String, dynamic> get _ctxPerms => mMap(_context['permissions']);
  List<Map<String, dynamic>> get _ctxInvoices =>
      mList(_context['invoices']);
  int get _allInquiriesCount => _products.fold(
      0, (sum, card) => sum + mList(card['notes']).length);

  @override
  void initState() {
    super.initState();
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
    _search.dispose();
    _reviewText.dispose();
    super.dispose();
  }

  void _apply(Map<String, dynamic> data) {
    _data = data;
    final focus = widget.focusProductId ?? mInt(data['focusProductId']);
    if (focus > 0) _expanded.add(focus);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = widget.partyId != null
          ? await _service.getPartyFile(widget.partyId!)
          : await _service.getProductFile(widget.productId ?? 0);
      if (!mounted) return;
      setState(() {
        _apply(data);
        _loading = false;
      });
      await _loadContext();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر جلب ملف الجوب أوردر، تحقق من الاتصال ثم حاول مرة أخرى.';
        _loading = false;
      });
    }
  }

  Future<void> _loadContext() async {
    final partyId = _partyId;
    if (partyId <= 0 || widget.debugSnapshot != null) return;
    try {
      final context = await _module.getFileContext(partyId);
      if (!mounted) return;
      setState(() => _context = context);
      final invoices = _ctxInvoices;
      if (invoices.isNotEmpty) {
        _reviewInvoiceId ??= mInt(invoices.first['invoiceId']);
        await _loadReview();
      }
    } catch (_) {
      // سياق الملف إضافة على البطاقات؛ فشله لا يحجب الملف نفسه.
    }
  }

  Future<void> _loadReview() async {
    final invoiceId = _reviewInvoiceId;
    if (invoiceId == null || invoiceId <= 0) return;
    try {
      final review = await _module.getReview(invoiceId);
      if (!mounted) return;
      setState(() => _review = review);
    } catch (_) {
      if (mounted) setState(() => _review = const {});
    }
  }

  Future<void> _reviewAction(
    Future<Map<String, dynamic>> Function() action,
    String success,
  ) async {
    if (_reviewBusy) return;
    setState(() => _reviewBusy = true);
    try {
      final result = await action();
      if (!mounted) return;
      jsSnack(context, mStr(result['message'], success));
      _reviewText.clear();
      setState(() => _affectsCost = false);
      await _loadReview();
      await _loadContext();
    } on ApiException catch (e) {
      if (mounted) jsSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) jsSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _reviewBusy = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final query = _search.text.trim();
    return _products.where((card) {
      if (_statusFilter == 'priced' && !mBool(card['isPriced'])) return false;
      if (_statusFilter == 'unpriced' &&
          (mBool(card['isPriced']) || mBool(card['cannotPrice']))) {
        return false;
      }
      if (_statusFilter == 'cannot' && !mBool(card['cannotPrice'])) {
        return false;
      }
      final invoices = mList(card['invoices']);
      if (_invoiceFilter == 'none' && invoices.isNotEmpty) return false;
      if (_invoiceFilter != 'all' && _invoiceFilter != 'none') {
        final id = int.tryParse(_invoiceFilter) ?? 0;
        if (!invoices.any((inv) => mInt(inv['transactionId']) == id)) return false;
      }
      if (_deliveryFilter != 'all' &&
          _deliveryState(card) != _deliveryFilter) {
        return false;
      }
      if (query.isNotEmpty && !mStr(card['name']).contains(query)) {
        return false;
      }
      return true;
    }).toList();
  }

  int _count(bool Function(Map<String, dynamic>) test) =>
      _products.where(test).length;

  String _deliveryState(Map<String, dynamic> card) {
    final invoices = mList(card['invoices']);
    if (invoices.isEmpty) return 'none';
    if (invoices.any((inv) => mBool(inv['late']))) return 'late';
    if (invoices.every((inv) => mBool(inv['delivered']))) return 'delivered';
    if (invoices.any((inv) => mBool(inv['partial']))) return 'partial';
    return 'notDelivered';
  }

  String _firstImage(dynamic images) {
    if (images is List && images.isNotEmpty) return images.first.toString();
    return '';
  }

  Future<void> _run(
    int productId,
    Future<Map<String, dynamic>> Function() action,
    String success,
  ) async {
    setState(() => _busyProduct = productId);
    try {
      final result = await action();
      if (!mounted) return;
      jsSnack(context, mStr(result['message'], success));
      await _load();
    } on ApiException catch (e) {
      if (mounted) jsSnack(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        jsSnack(context, 'تعذر تنفيذ الإجراء، حاول مرة أخرى.', error: true);
      }
    } finally {
      if (mounted) setState(() => _busyProduct = null);
    }
  }

  Future<String?> _textDialog({
    required String title,
    required String hint,
    required String action,
    int maxLines = 4,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLines: maxLines,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(dialogContext, text);
            },
            child: Text(action),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _inquiry(Map<String, dynamic> card) async {
    var fromFactory = _canAsk;
    var target = 'المنتج كله';
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('استفسار'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MChip(
                    label: 'المنتج كله',
                    active: target == 'المنتج كله',
                    onTap: () =>
                        setDialogState(() => target = 'المنتج كله'),
                  ),
                  for (final piece in mList(card['components']))
                    MChip(
                      label: mStr(piece['name'], 'قطعة'),
                      active: target == mStr(piece['name']),
                      onTap: () => setDialogState(
                          () => target = mStr(piece['name'])),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_canAsk && _canAnswer) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    MChip(
                      label: 'بصفة المصنع',
                      active: fromFactory,
                      onTap: () =>
                          setDialogState(() => fromFactory = true),
                    ),
                    MChip(
                      label: 'بصفة المبيعات',
                      active: !fromFactory,
                      onTap: () => setDialogState(() => fromFactory = false),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: controller,
                maxLines: 4,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'اكتب الاستفسار عن هذا المنتج',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty) return;
                Navigator.pop(dialogContext, value);
              },
              child: const Text('إرسال'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (text == null || !mounted) return;
    await _run(
      mInt(card['productId']),
      () => _service.addInquiry(mInt(card['productId']),
          fromFactory: fromFactory, text: text, target: target),
      'تم إرسال الاستفسار',
    );
  }

  Future<void> _changeRequest(Map<String, dynamic> card) async {
    final text = await _textDialog(
      title: 'طلب تعديل',
      hint: 'اكتب التعديل المطلوب من المصنع',
      action: 'إرسال الطلب',
    );
    if (text == null || !mounted) return;
    await _run(
      mInt(card['productId']),
      () => _service.requestChange(mInt(card['productId']), text),
      'تم إرسال طلب التعديل',
    );
  }

  Future<void> _noPrice(Map<String, dynamic> card) async {
    final reason = await _textDialog(
      title: 'لا يمكن التسعير',
      hint: 'سبب الامتناع عن التسعير (إجباري)',
      action: 'تأكيد الامتناع',
    );
    if (reason == null || !mounted) return;
    await _run(
      mInt(card['productId']),
      () => _service.noPrice(mInt(card['productId']), reason),
      'تم تسجيل الامتناع عن التسعير',
    );
  }

  Future<void> _approveAlternative(
    Map<String, dynamic> card,
    Map<String, dynamic> alternative,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('اعتماد البديل'),
        content: Text(
          'اعتماد «${mStr(alternative['name'], 'البديل')}» بديلًا أساسيًا لهذا المنتج؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('اعتماد البديل'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      mInt(card['productId']),
      () => _service.approveAlternative(
        mInt(card['productId']),
        mInt(alternative['alternativeId']),
      ),
      'تم اعتماد البديل',
    );
  }

  void _openPricing(Map<String, dynamic> card) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobSpecPricingScreen(
          productId: mInt(card['productId']),
          productName: mStr(card['name']),
        ),
      ),
    ).then((_) {
      if (mounted) _load();
    });
  }

  void _openAlternative(Map<String, dynamic> card) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobSpecAlternativeScreen(
          productId: mInt(card['productId']),
          productName: mStr(card['name']),
        ),
      ),
    ).then((_) {
      if (mounted) _load();
    });
  }

  void _showSheet(String title, List<Widget> children) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.classicCard(isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showInquiries(Map<String, dynamic> card) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inquiries = mList(card['notes']);
    _showSheet('استفسارات ${mStr(card['name'])}', [
      if (inquiries.isEmpty)
        Text(
          'لا توجد استفسارات على هذا المنتج.',
          style: TextStyle(color: AppColors.classicText2(isDark)),
        ),
      for (final inquiry in inquiries) ...[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StatusBadge(
                    label: mStr(inquiry['target']) == 'طلب تعديل'
                        ? 'طلب تعديل'
                        : 'من ${mStr(inquiry['side'], 'المصنع')}',
                    color: AppColors.classicInfo(isDark),
                    small: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${mStr(inquiry['by'])} • ${mDateTimeText(inquiry['when'])}',
                      style: TextStyle(
                        color: AppColors.classicText2(isDark),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(mStr(inquiry['text'])),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }

  void _showHistory(Map<String, dynamic> card) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final history = mList(card['changes']);
    _showSheet('سجل تغيرات ${mStr(card['name'])}', [
      if (history.isEmpty)
        Text(
          'لا توجد تغيرات مسجلة على هذا المنتج.',
          style: TextStyle(color: AppColors.classicText2(isDark)),
        ),
      for (final entry in history) ...[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mDateTimeText(entry['when']),
                style: TextStyle(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 6),
              Text(mStr(entry['text'])),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }

  Widget _sectionTitle(String title, IconData icon) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.classicGold(isDark)),
          const SizedBox(width: 7),
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }

  Widget _invoiceRow(Map<String, dynamic> invoice) {
    final invoiceId = mInt(invoice['transactionId']);
    Map<String, dynamic>? ctxInvoice;
    for (final row in _ctxInvoices) {
      if (mInt(row['invoiceId']) == invoiceId) ctxInvoice = row;
    }
    final sample = ctxInvoice == null ? null : ctxInvoice['sample'];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final late = mBool(invoice['late']);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'فاتورة ${mStr(invoice['number'], '#${mInt(invoice['transactionId'])}')}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              StatusBadge(
                label: mStr(invoice['deliveryText'], 'غير مسلمة'),
                color: late
                    ? AppColors.classicError(isDark)
                    : AppColors.classicInfo(isDark),
                icon: late
                    ? Icons.warning_amber_rounded
                    : Icons.local_shipping_rounded,
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (mStr(invoice['invoiceDate']).isNotEmpty)
                'التاريخ: ${mDate(invoice['invoiceDate'])}',
              if (mStr(invoice['dueDate']).isNotEmpty)
                'التسليم: ${mDate(invoice['dueDate'])}',
            ].join(' • '),
            style: TextStyle(
              color: AppColors.classicText2(isDark),
              fontSize: 12,
              height: 1.5,
            ),
          ),
          if (sample is Map) ...[
            const SizedBox(height: 8),
            mInfoLine(context, isDark, 'حالة العينة',
                mStr(sample['stateText'], 'لا عينة')),
            if (mStr(sample['note']).isNotEmpty)
              mInfoLine(context, isDark, 'وصف العينة',
                  mStr(sample['note'])),
            if (mStr(sample['responsibleName']).isNotEmpty)
              mInfoLine(context, isDark, 'مسؤول العينة',
                  mStr(sample['responsibleName'])),
            if (mStr(sample['imagePath']).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: jsImage(isDark, sample['imagePath'], size: 92),
              ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (mBool(_perms['canSeeInvoices']))
                SizedBox(
                  width: 190,
                  child: MActionButton(
                    label: 'الفاتورة',
                    icon: Icons.receipt_long_rounded,
                    color: AppColors.classicInfo(isDark),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => InvoiceDetailsScreen(
                          transactionId: invoiceId,
                          username: widget.username,
                        ),
                      ),
                    ),
                  ),
                ),
              if (mBool(_perms['canOpenExecution']))
                SizedBox(
                  width: 190,
                  child: MActionButton(
                    label: 'أمر التنفيذ',
                    icon: Icons.precision_manufacturing_rounded,
                    color: AppColors.classicGold(isDark),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExecutionOrderDetailScreen(
                          invoiceId: invoiceId,
                          userId: widget.userId,
                          username: widget.username,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pieceRow(Map<String, dynamic> piece,
      [Map<String, dynamic>? card]) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          jsImage(isDark, _firstImage(piece['images']), size: 56),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mStr(piece['name'], 'قطعة'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    'الكمية: ${mQty(piece['quantity'])}',
                    if (mStr(piece['linkedName']).isNotEmpty)
                      'المنتج المرتبط: ${mStr(piece['linkedName'])}',
                  ].join(' • '),
                  style: TextStyle(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12,
                  ),
                ),
                jsSpecText(context, isDark, piece['specText']),
                if (piece['images'] is List &&
                    (piece['images'] as List).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final image in piece['images'] as List) ...[
                          Column(
                            children: [
                              jsImage(isDark, image, size: 72),
                              const SizedBox(height: 3),
                              const Text('صورة قطعة',
                                  style: TextStyle(fontSize: 11)),
                            ],
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                MActionButton(
                  label: 'سجل تغير القطعة',
                  icon: Icons.history_rounded,
                  color: AppColors.classicInfo(isDark),
                  onTap: () => _pieceHistory(card, piece),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _pieceHistory(
      Map<String, dynamic>? card, Map<String, dynamic> piece) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final changes = card == null
        ? const <Map<String, dynamic>>[]
        : mList(card['changes'])
            .where((c) =>
                mInt(c['componentId']) == mInt(piece['componentId']))
            .toList();
    _showSheet('سجل تغير ${mStr(piece['name'], 'القطعة')}', [
      if (changes.isEmpty)
        Text(
          'لا تغيرات مسجلة على هذه القطعة.',
          style: TextStyle(color: AppColors.classicText2(isDark)),
        ),
      for (final entry in changes) ...[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mDateTimeText(entry['when']),
                style: TextStyle(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 6),
              Text(mStr(entry['text'])),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }

  Future<void> _addProductImages(Map<String, dynamic> card) async {
    final invoices = mList(card['invoices']);
    if (invoices.isEmpty) {
      jsSnack(
        context,
        'إضافة صور المنتج تحتاج فاتورة مرتبطة بهذا المنتج.',
        error: true,
      );
      return;
    }
    var invoiceId = mInt(invoices.first['transactionId']);
    if (invoices.length > 1) {
      final chosen = await showDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('اختر فاتورة الصور'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final invoice in invoices)
                  ListTile(
                    title: Text(
                        'فاتورة ${mStr(invoice['number'], '#${mInt(invoice['transactionId'])}')}'),
                    onTap: () => Navigator.pop(dialogContext,
                        mInt(invoice['transactionId'])),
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
      invoiceId = chosen;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobOrderGalleryScreen(
          invoiceId: invoiceId,
          userId: widget.userId,
          username: widget.username,
          focusProductId: mInt(card['productId']),
        ),
      ),
    ).then((_) {
      if (mounted) _loadReview();
    });
  }

  Widget _alternativeCard(
    Map<String, dynamic> card,
    Map<String, dynamic> alternative,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final approved = mBool(alternative['isApproved']);
    final rejected = false;
    final images = alternative['images'] is List
        ? (alternative['images'] as List)
        : const [];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: approved
              ? AppColors.classicSuccess(isDark).withValues(alpha: 0.55)
              : AppColors.classicBorder(isDark),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  mStr(alternative['name'], 'بديل'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              StatusBadge(
                label: approved
                    ? 'بديل معتمد'
                    : rejected
                        ? 'بديل مرفوض'
                        : 'بديل مقترح',
                color: approved
                    ? AppColors.classicSuccess(isDark)
                    : rejected
                        ? AppColors.classicError(isDark)
                        : AppColors.classicWarning(isDark),
                icon: approved
                    ? Icons.verified_rounded
                    : Icons.swap_horiz_rounded,
                small: true,
              ),
            ],
          ),
          if (mStr(alternative['summary']).isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              mStr(alternative['summary']),
              style: const TextStyle(height: 1.55),
            ),
          ],
          jsSpecText(context, isDark, alternative['specText']),
          if (mStr(alternative['manufacturing']).isNotEmpty) ...[
            const SizedBox(height: 8),
            mInfoLine(
              context,
              isDark,
              'وصف التصنيع',
              mStr(alternative['manufacturing']),
            ),
          ],
          if (mInt(alternative['period']) > 0) ...[
            const SizedBox(height: 6),
            mInfoLine(
              context,
              isDark,
              'مدة التصنيع',
              '${mInt(alternative['period'])} يوم',
            ),
          ],
          if (images.isNotEmpty) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final image in images) ...[
                    jsImage(isDark, image, size: 72),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ],
          if (_canAnswer && !approved) ...[
            const SizedBox(height: 12),
            MActionButton(
              label: 'اعتماد البديل',
              icon: Icons.verified_rounded,
              color: AppColors.classicSuccess(isDark),
              busy: _busyProduct == mInt(card['productId']),
              onTap: () => _approveAlternative(card, alternative),
            ),
          ],
        ],
      ),
    );
  }

  Widget _productDetail(Map<String, dynamic> card) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final images = card['images'] is List ? (card['images'] as List) : const [];
    final invoices = mList(card['invoices']);
    final pieces = mList(card['components']);
    final alternatives = mList(card['alternatives']);
    final needsReply = mBool(card['needsReply']);
    final cannotPrice = mBool(card['cannotPrice']);
    final busy = _busyProduct == mInt(card['productId']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cannotPrice) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.classicError(isDark).withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: AppColors.classicError(isDark).withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'لا يمكن التسعير',
                  style: TextStyle(
                    color: AppColors.classicError(isDark),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (mStr(card['refusalReason']).isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(mStr(card['refusalReason']),
                      style: const TextStyle(height: 1.55)),
                ],
                if (mStr(card['refusalBy']).isNotEmpty ||
                    mStr(card['refusalWhen']).isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    '${mStr(card['refusalBy'])} • ${mDateTimeText(card['refusalWhen'])}',
                    style: TextStyle(
                      color: AppColors.classicText2(isDark),
                      fontSize: 12,
                    ),
                  ),
                ],
                if (mBool(card['hadPreviousPrice'])) ...[
                  const SizedBox(height: 5),
                  const Text(
                    'السعر السابق لا يسري.',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ],
            ),
          ),
        ],
        _sectionTitle('المواصفات', Icons.list_alt_rounded),
        jsSpecText(context, isDark, card['specText']),
        if (mStr(card['description']).isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(mStr(card['description']), style: const TextStyle(height: 1.6)),
        ],
        if (mStr(card['manufacturing']).isNotEmpty) ...[
          const SizedBox(height: 8),
          mInfoLine(
            context,
            isDark,
            'ملاحظات التصنيع',
            mStr(card['manufacturing']),
          ),
        ],
        if (images.isNotEmpty) ...[
          _sectionTitle('صور المنتج', Icons.photo_library_rounded),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final image in images) ...[
                  jsImage(isDark, image, size: 92),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
        if (invoices.isNotEmpty) ...[
          _sectionTitle('الفواتير المرتبطة', Icons.receipt_long_rounded),
          for (final invoice in invoices) _invoiceRow(invoice),
        ],
        if (pieces.isNotEmpty) ...[
          _sectionTitle('القطع (${pieces.length})', Icons.widgets_rounded),
          for (final piece in pieces) _pieceRow(piece, card),
        ],
        if (alternatives.isNotEmpty) ...[
          _sectionTitle('رد المصنع والبدائل', Icons.swap_horiz_rounded),
          for (final alternative in alternatives)
            _alternativeCard(card, alternative),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SizedBox(
              width: 190,
              child: MActionButton(
                label: 'عرض المنتج',
                icon: Icons.visibility_rounded,
                color: AppColors.classicInfo(isDark),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProductDetailsScreen(
                      productId: mInt(card['productId']),
                      username: widget.username,
                    ),
                  ),
                ),
              ),
            ),
            if (mBool(_ctxPerms['canAddImages']))
              SizedBox(
                width: 190,
                child: MActionButton(
                  label: 'إضافة صور المنتج',
                  icon: Icons.add_a_photo_rounded,
                  color: AppColors.classicGold(isDark),
                  onTap: () => _addProductImages(card),
                ),
              ),
            if (_canPrice &&
                (needsReply ||
                    cannotPrice ||
                    mBool(card['hasOpenChangeRequest'])))
              SizedBox(
                width: 190,
                child: MActionButton(
                  label: cannotPrice ? 'إعادة التسعير' : 'تسعير المنتج',
                  icon: Icons.calculate_rounded,
                  color: AppColors.gold,
                  onTap: () => _openPricing(card),
                ),
              ),
            if (_canSeeCost && !_canPrice)
              SizedBox(
                width: 190,
                child: MActionButton(
                  label: 'عرض التكلفة',
                  icon: Icons.calculate_rounded,
                  color: AppColors.classicInfo(isDark),
                  onTap: () => _openPricing(card),
                ),
              ),
            if (_canProposeAlternative)
              SizedBox(
                width: 190,
                child: MActionButton(
                  label: 'اقتراح بديل',
                  icon: Icons.swap_horiz_rounded,
                  color: AppColors.classicInfo(isDark),
                  onTap: () => _openAlternative(card),
                ),
              ),
            if (_canPrice &&
                (needsReply ||
                    cannotPrice ||
                    mBool(card['hasOpenChangeRequest'])))
              SizedBox(
                width: 190,
                child: MActionButton(
                  label: 'لا يمكن التسعير',
                  icon: Icons.block_rounded,
                  color: AppColors.classicError(isDark),
                  busy: busy,
                  onTap: () => _noPrice(card),
                ),
              ),
            if (_canAsk || _canAnswer)
              SizedBox(
                width: 190,
                child: MActionButton(
                  label: 'استفسار',
                  icon: Icons.help_outline_rounded,
                  color: AppColors.classicWarning(isDark),
                  busy: busy,
                  onTap: () => _inquiry(card),
                ),
              ),
            if (_canAnswer)
              SizedBox(
                width: 190,
                child: MActionButton(
                  label: 'طلب تعديل',
                  icon: Icons.edit_note_rounded,
                  color: AppColors.classicWarning(isDark),
                  busy: busy,
                  onTap: () => _changeRequest(card),
                ),
              ),
            SizedBox(
              width: 190,
              child: MActionButton(
                label: 'الاستفسارات (${mList(card['notes']).length})',
                icon: Icons.forum_rounded,
                color: AppColors.classicInfo(isDark),
                onTap: () => _showInquiries(card),
              ),
            ),
            SizedBox(
              width: 190,
              child: MActionButton(
                label: 'سجل التغيرات',
                icon: Icons.history_rounded,
                color: isDark ? AppColors.neutralLight : AppColors.neutral,
                onTap: () => _showHistory(card),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _productCard(Map<String, dynamic> card) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final productId = mInt(card['productId']);
    final expanded = _expanded.contains(productId);
    final invoices = mList(card['invoices']);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() {
              if (expanded) {
                _expanded.remove(productId);
              } else {
                _expanded.add(productId);
              }
            }),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                jsImage(isDark, _firstImage(card['images']), size: 76),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mStr(card['name'], 'منتج'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          jsStatusBadge(isDark, card),
                          if (mInt(card['period']) > 0)
                            StatusBadge(
                              label: '${mInt(card['period'])} يوم تصنيع',
                              color: AppColors.classicInfo(isDark),
                              icon: Icons.schedule_rounded,
                              small: true,
                            ),
                          if (mList(card['components']).isNotEmpty)
                            StatusBadge(
                              label: '${mList(card['components']).length} قطعة',
                              color: AppColors.gold,
                              icon: Icons.widgets_rounded,
                              small: true,
                            ),
                          if (mBool(card['hasOpenChangeRequest']))
                            StatusBadge(
                              label: 'طلب تعديل مفتوح',
                              color: AppColors.classicWarning(isDark),
                              icon: Icons.edit_note_rounded,
                              small: true,
                            ),
                          if (invoices.isNotEmpty)
                            StatusBadge(
                              label: mStr(invoices.first['deliveryText'],
                                  'مرتبط بفاتورة'),
                              color: invoices.any((inv) => mBool(inv['late']))
                                  ? AppColors.classicError(isDark)
                                  : AppColors.classicInfo(isDark),
                              icon: Icons.local_shipping_rounded,
                              small: true,
                            ),
                        ],
                      ),
                      if (mStr(card['createdAt']).isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Text(
                          'أضيف: ${mDate(card['createdAt'])}',
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.classicText2(isDark),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: AppColors.classicText2(isDark),
                ),
              ],
            ),
          ),
          if (expanded) ...[
            const SizedBox(height: 8),
            Divider(color: AppColors.classicBorder(isDark)),
            _productDetail(card),
          ],
        ],
      ),
    );
  }


  // ═══ الشريط العلوي والمقاعد ومراجعة التنفيذ داخل الملف ═══

  Widget _topBar(bool isDark) {
    Widget chip(String label, IconData icon, VoidCallback onTap) =>
        SizedBox(
          width: 200,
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
        if (mBool(_ctxPerms['canRequestOpinion']))
          chip('طلب رأي', Icons.record_voice_over_rounded, _opinionDialog),
        chip('الاستفسارات ($_allInquiriesCount)', Icons.forum_rounded,
            _allInquiries),
        if (_canSeeOrderCosts && _products.isNotEmpty)
          chip('تكاليف الأوردر', Icons.calculate_rounded, _orderCosts),
        chip('مساعدة', Icons.help_outline_rounded, _helpDialog),
        chip('طباعة', Icons.print_rounded, _printDialog),
      ],
    );
  }

  Future<void> _opinionDialog() async {
    final recipients = mList(_context['opinionRecipients']);
    final selected = <String>{};
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('طلب رأي'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'يُرسل لمهندسي التنفيذ ومديري المصنع والإنتاج '
                  'المختارين فقط، ولا يقفل المراجعة ولا يغير '
                  'التكلفة ولا يصل للمبيعات.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  maxLines: 4,
                  autofocus: true,
                  decoration:
                      const InputDecoration(hintText: 'نص طلب الرأي'),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MChip(
                      label: 'اختيار الكل',
                      active: selected.length == recipients.length &&
                          recipients.isNotEmpty,
                      onTap: () => setDialogState(() {
                        selected
                          ..clear()
                          ..addAll(recipients
                              .map((r) => mStr(r['username'])));
                      }),
                    ),
                    MChip(
                      label: 'إلغاء الاختيار',
                      active: selected.isEmpty,
                      onTap: () =>
                          setDialogState(() => selected.clear()),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (recipients.isEmpty)
                  const Text('لا مستقبلين مؤهلين مسجلين.'),
                for (final recipient in recipients)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(mStr(recipient['name'],
                        mStr(recipient['username']))),
                    subtitle: Text(mStr(recipient['roleLabel'])),
                    value: selected.contains(mStr(recipient['username'])),
                    onChanged: (value) => setDialogState(() {
                      final username = mStr(recipient['username']);
                      if (value == true) {
                        selected.add(username);
                      } else {
                        selected.remove(username);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty ||
                    selected.isEmpty) {
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('إرسال طلب الرأي'),
            ),
          ],
        ),
      ),
    );
    final text = controller.text.trim();
    controller.dispose();
    if (confirmed != true || !mounted) return;
    await _reviewAction(
      () => _module.requestOpinion(
        _partyId,
        text: text,
        usernames: selected.toList(),
        invoiceId: _reviewInvoiceId,
      ),
      'أُرسل طلب الرأي',
    );
  }

  void _allInquiries() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    _showSheet('الاستفسارات ($_allInquiriesCount)', [
      if (_allInquiriesCount == 0)
        Text(
          'لا توجد استفسارات على منتجات هذا الجوب أوردر.',
          style: TextStyle(color: AppColors.classicText2(isDark)),
        ),
      for (final card in _products)
        for (final inquiry in mList(card['notes'])) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${mStr(card['name'], 'منتج')} · '
                  '${mStr(inquiry['target'], 'المنتج كله')}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'من ${mStr(inquiry['side'], 'المصنع')} · '
                  '${mStr(inquiry['by'])} · '
                  '${mDateTimeText(inquiry['when'])}',
                  style: TextStyle(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                Text(mStr(inquiry['text'])),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
    ]);
  }

  void _orderCosts() {
    _showSheet('تكاليف الأوردر', [
      for (final card in _products) ...[
        AppCard(
          onTap: () {
            Navigator.pop(context);
            _openPricing(card);
          },
          child: Row(
            children: [
              Expanded(
                child: Text(
                  mStr(card['name'], 'منتج'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const Icon(Icons.chevron_left_rounded),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }

  void _helpDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('مساعدة — الجوب أوردر'),
        content: const SingleChildScrollView(
          child: Text(
            'ملف الجوب أوردر يجمع منتجات العميل ومقاعد مهندسي '
            'التصميم والتنفيذ وموظف المبيعات ومراجعة التنفيذ.\n\n'
            'المراجعة: ينهي مهندس التنفيذ مراجعته بعد اكتمال '
            'الصور المطلوبة، ثم يغلق مدير المصنع ومدير الإنتاج '
            'دوريهما باعتماد مبدئي أو طلب تعديل (وطلب التعديل '
            'يغلب)، ثم تتابع المبيعات والتصميم العميل حتى '
            '«معتمد ومنتهى».\n\n'
            'الصور: 3D واحدة مطلوبة لكل منتج، و2D وتصميم تصنيع '
            'لكل مكوّن، والعينة والنهائية اختياريتان. صور '
            'الكتالوج اقتراحات حتى اعتماد المهندس، والناقص '
            'يظهر في «مهامي» ومركز المراجعة.\n\n'
            'طلب الرأي إشعار فقط للمختارين من مهندسي التنفيذ '
            'ومديري المصنع والإنتاج. ورقة الجوب أوردر للطباعة '
            'بلا أسعار ولا تكاليف دائمًا.',
            style: TextStyle(height: 1.7),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('فهمت'),
          ),
        ],
      ),
    );
  }

  Future<void> _printDialog() async {
    final canSelect = mBool(_ctxPerms['canSelectSheetProducts']);
    final invoices = _ctxInvoices;
    if (invoices.isEmpty && !canSelect) {
      jsSnack(
        context,
        'لا فواتير لهذا العميل لطباعة ورقتها، واختيار منتجات '
        'دون فاتورة لأصحاب صلاحية الورقة وطاقم الإنتاج والمصنع '
        'والمهندسين ومدير الحسابات والأدمن، ولموظف المبيعات '
        'لعملائه فقط.',
        error: true,
      );
      return;
    }
    final chosen = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('طباعة ورقة الجوب أوردر'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final invoice in invoices)
                ListTile(
                  leading: const Icon(Icons.receipt_long_rounded),
                  title: Text(
                      'فاتورة ${mStr(invoice['invoiceNumber'])}'),
                  subtitle: Text(
                      '${mDate(invoice['invoiceDate'])} · '
                      '${mInt(invoice['itemCount'])} بند'),
                  onTap: () => Navigator.pop(
                      dialogContext, mInt(invoice['invoiceId'])),
                ),
              if (canSelect)
                ListTile(
                  leading: const Icon(Icons.chair_rounded),
                  title: const Text('منتجات دون فاتورة'),
                  subtitle: const Text(
                      'بحث بالعميل والهاتف والمنتج وكوده ورقم الفاتورة'),
                  onTap: () => Navigator.pop(dialogContext, 0),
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
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => chosen == 0
            ? JobOrderSheetPickerScreen(
                userId: widget.userId,
                username: widget.username,
              )
            : JobOrderSheetScreen(
                invoiceId: chosen,
                userId: widget.userId,
                username: widget.username,
              ),
      ),
    );
  }

  Widget _seatsCard(bool isDark) {
    final people = mMap(_context['people']);
    final history = mList(_context['executionAssignHistory']);
    final assignByInvoice = mMap(_ctxPerms['canAssignExecutionByInvoice']);
    final canAssignAny =
        assignByInvoice.values.any((v) => v == true);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'مقاعد المهندسين',
            icon: Icons.engineering_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'مهندس التصميم',
              mStr(people['designName'], 'لم يُستلم')),
          mInfoLine(context, isDark, 'مهندس التنفيذ',
              mStr(people['executionName'], 'لم يُستلم')),
          mInfoLine(context, isDark, 'موظف المبيعات',
              mStr(people['salesName'], 'غير مسجّل')),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (mBool(_ctxPerms['canTransferDesign']))
                SizedBox(
                  width: 200,
                  child: MActionButton(
                    label: 'تحويل مهندس التصميم',
                    icon: Icons.swap_horiz_rounded,
                    color: AppColors.classicInfo(isDark),
                    busy: _reviewBusy,
                    onTap: _transferDesignDialog,
                  ),
                ),
              if (canAssignAny)
                SizedBox(
                  width: 220,
                  child: MActionButton(
                    label: mStr(people['executionName']).isEmpty
                        ? 'تعيين مهندس التنفيذ'
                        : 'تغيير مهندس التنفيذ',
                    icon: Icons.assignment_ind_rounded,
                    color: AppColors.classicGold(isDark),
                    busy: _reviewBusy,
                    onTap: _assignExecutionDialog,
                  ),
                ),
            ],
          ),
          if (history.isNotEmpty) ...[
            _sectionTitle('سجل تعيين مهندس التنفيذ', Icons.history_rounded),
            for (final entry in history) ...[
              Text(
                '${mBool(entry['isChange']) ? 'تغيير' : 'تعيين'}: '
                '${mStr(entry['oldName'], '—')} ← '
                '${mStr(entry['newName'])}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                [
                  if (mStr(entry['reason']).isNotEmpty)
                    'السبب: ${mStr(entry['reason'])}',
                  if (mStr(entry['invoiceNumber']).isNotEmpty)
                    'فاتورة ${mStr(entry['invoiceNumber'])}',
                  '${mStr(entry['assignedBy'])} · '
                      '${mDateTimeText(entry['assignedAt'])}',
                ].join(' · '),
                style: TextStyle(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }

  Future<Map<String, dynamic>?> _engineerDialog({
    required String title,
    required List<Map<String, dynamic>> options,
    required String currentName,
  }) async {
    int? employeeId;
    final controller = TextEditingController();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'العميل: ${mStr(mMap(_context['party'])['partyName'], mStr(_customer['partyName']))}'
                  '${currentName.isEmpty ? '' : '\nالحالي: $currentName'}',
                  style: const TextStyle(height: 1.6),
                ),
                const SizedBox(height: 12),
                if (options.isEmpty)
                  const Text('لا مهندسين مؤهلين مسجلين.'),
                for (final option in options)
                  RadioListTile<int>(
                    contentPadding: EdgeInsets.zero,
                    title: Text(mStr(option['name'], 'مهندس')),
                    value: mInt(option['employeeId']),
                    groupValue: employeeId,
                    onChanged: (value) =>
                        setDialogState(() => employeeId = value),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      hintText: 'السبب (إلزامي)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (employeeId == null ||
                    controller.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(dialogContext, {
                  'employeeId': employeeId,
                  'reason': controller.text.trim(),
                });
              },
              child: const Text('تأكيد'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _transferDesignDialog() async {
    final people = mMap(_context['people']);
    final choice = await _engineerDialog(
      title: 'تحويل مهندس التصميم',
      options: mList(_context['designEngineerOptions']),
      currentName: mStr(people['designName']),
    );
    if (choice == null || !mounted) return;
    await _reviewAction(
      () => _module.transferDesign(
        _partyId,
        mInt(choice['employeeId']),
        reason: mStr(choice['reason']),
      ),
      'حُوّل مهندس التصميم',
    );
  }

  Future<void> _assignExecutionDialog() async {
    final assignByInvoice = mMap(_ctxPerms['canAssignExecutionByInvoice']);
    final allowed = _ctxInvoices
        .where((inv) => assignByInvoice['${mInt(inv['invoiceId'])}'] == true)
        .toList();
    if (allowed.isEmpty) return;
    var invoiceId = mInt(allowed.first['invoiceId']);
    if (allowed.length > 1) {
      final chosen = await showDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('اختر فاتورة التعيين'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'الأدمن ومدير المصنع يعيّنان ويغيّران دائمًا. '
                  'قبل اعتماد العميل يعيّن مهندس التصميم المسند '
                  'ويحوّل مهندس التنفيذ الحالي، وبعده التغيير '
                  'لمدير المصنع أو الأدمن والتعيين الأول ممكن '
                  'لمهندس التصميم المسند.',
                ),
                for (final invoice in allowed)
                  ListTile(
                    title: Text(
                        'فاتورة ${mStr(invoice['invoiceNumber'])}'),
                    subtitle: Text(mBool(invoice['clientApproved'])
                        ? 'اعتمد العميل'
                        : 'لم يعتمد العميل بعد'),
                    onTap: () => Navigator.pop(
                        dialogContext, mInt(invoice['invoiceId'])),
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
      invoiceId = chosen;
    }
    final people = mMap(_context['people']);
    final choice = await _engineerDialog(
      title: mStr(people['executionName']).isEmpty
          ? 'تعيين مهندس التنفيذ'
          : 'تغيير مهندس التنفيذ',
      options: mList(_context['executionEngineerOptions']),
      currentName: mStr(people['executionName']),
    );
    if (choice == null || !mounted) return;
    await _reviewAction(
      () => _module.assignExecution(
        invoiceId,
        mInt(choice['employeeId']),
        reason: mStr(choice['reason']),
      ),
      'عُيّن مهندس التنفيذ',
    );
  }

  Widget _reviewSection(bool isDark) {
    final actions = mMap(_review['actions']);
    final gallery = mMap(_review['gallerySummary']);
    final missing = mInt(gallery['missingCount']);
    final phase = mStr(_review['phase']);
    final closed = mBool(_review['closed']);
    final steps = [
      ('مراجعة مهندس التنفيذ', phase == 'Reviewing' && !closed),
      ('إغلاق المديرين', phase == 'WaitingManagers' && !closed),
      ('متابعة العميل', phase == 'FollowUp' && !closed),
      ('معتمد ومنتهى', closed),
    ];
    Widget action(String label, IconData icon, Color color,
            VoidCallback onTap) =>
        SizedBox(
          width: 210,
          child: MActionButton(
            label: label,
            icon: icon,
            color: color,
            busy: _reviewBusy,
            onTap: onTap,
          ),
        );
    Future<void> entry(String kind,
            {String? target, String? seat, bool bodyRequired = true}) =>
        _reviewAction(
          () => _module.addReviewEntry(
            _reviewInvoiceId!,
            kind: kind,
            body: _reviewText.text.trim(),
            target: target,
            seat: seat,
            affectsCost: _affectsCost,
          ),
          'سُجلت الحركة',
        );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'مراجعة التنفيذ',
            subtitle: _review.isEmpty
                ? 'اختر فاتورة المراجعة'
                : '${mStr(_review['phaseText'])} · '
                    'الجولة ${mInt(_review['roundNo'])}',
            icon: Icons.fact_check_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final invoice in _ctxInvoices)
                MChip(
                  label: 'فاتورة ${mStr(invoice['invoiceNumber'])}',
                  active:
                      _reviewInvoiceId == mInt(invoice['invoiceId']),
                  onTap: () {
                    setState(() =>
                        _reviewInvoiceId = mInt(invoice['invoiceId']));
                    _loadReview();
                  },
                ),
            ],
          ),
          if (_ctxInvoices.isEmpty) ...[
            const SizedBox(height: 8),
            const Text('لا فواتير لهذا العميل لمراجعة تنفيذها.'),
          ] else if (_review.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final product in mList(_review['products']))
              mInfoLine(
                context,
                isDark,
                mStr(product['productName'], 'منتج'),
                'الكمية ${mQty(product['quantity'])}'
                '${mStr(product['alternativeName']).isEmpty ? '' : ' · بديل: ${mStr(product['alternativeName'])}'}',
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final step in steps)
                  StatusBadge(
                    label: step.$1,
                    color: step.$2
                        ? AppColors.classicSuccess(isDark)
                        : AppColors.classicInfo(isDark),
                    icon: step.$2
                        ? Icons.play_circle_fill_rounded
                        : Icons.circle_outlined,
                    small: true,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            mInfoLine(context, isDark, 'دورك',
                mBool(_review['yourTurn']) ? 'دورك الآن' : 'ليس دورك الآن'),
            mInfoLine(context, isDark, 'المطلوب الآن',
                mStr(_review['requiredNow'])),
            mInfoLine(context, isDark, 'المسؤول',
                mStr(_review['responsible'])),
            mInfoLine(context, isDark, 'إغلاق مدير المصنع',
                mStr(_review['factoryCloseText'], 'لم يغلق بعد')),
            mInfoLine(context, isDark, 'إغلاق مدير الإنتاج',
                mStr(_review['productionCloseText'], 'لم يغلق بعد')),
            mInfoLine(
              context,
              isDark,
              'الصور الجاهزة',
              '${mInt(gallery['readyCount'])} من '
              '${mInt(gallery['requiredCount'])}'
              '${missing > 0 ? ' · ناقص $missing: ${mStr(gallery['missingText'])}' : ''}',
            ),
            if (_review['lastEntry'] is Map)
              mInfoLine(
                context,
                isDark,
                'آخر حركة',
                '${mStr(mMap(_review['lastEntry'])['kindText'])} · '
                '${mStr(mMap(_review['lastEntry'])['createdBy'])} · '
                '${mDateTimeText(mMap(_review['lastEntry'])['createdAt'])}',
              ),
            _sectionTitle('سجل الجولة الحالية', Icons.history_rounded),
            if (mList(_review['roundEntries']).isEmpty)
              const Text('لا حركات في هذه الجولة بعد.'),
            for (final e in mList(_review['roundEntries'])) ...[
              Text(
                '${mStr(e['kindText'])} · ${mStr(e['createdBy'])} · '
                '${mDateTimeText(e['createdAt'])}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (mStr(e['body']).isNotEmpty)
                Text(mStr(e['body']), style: const TextStyle(height: 1.6)),
              if (mBool(e['affectsCost']))
                Text(
                  'له أثر على التكلفة',
                  style: TextStyle(
                    color: AppColors.classicWarning(isDark),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 6),
            TextField(
              controller: _reviewText,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'نص الاستفسار أو الملاحظة أو طلب التعديل',
                border: OutlineInputBorder(),
              ),
            ),
            if (mBool(actions['canMarkCost']))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('له أثر على التكلفة'),
                value: _affectsCost,
                onChanged: (value) =>
                    setState(() => _affectsCost = value == true),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (mBool(actions['canFinish']))
                  action(
                    'إنهاء المراجعة',
                    Icons.task_alt_rounded,
                    AppColors.classicSuccess(isDark),
                    missing > 0
                        ? () => jsSnack(
                              context,
                              'إنهاء المراجعة بعد اكتمال الصور '
                              'المطلوبة. الناقص: '
                              '${mStr(gallery['missingText'])}',
                              error: true,
                            )
                        : () => entry('Finish', bodyRequired: false),
                  ),
                if (mBool(actions['canCloseFactory'])) ...[
                  action(
                    'اعتماد مبدئي للمصنع',
                    Icons.verified_rounded,
                    AppColors.classicSuccess(isDark),
                    () => entry('Preliminary',
                        seat: 'Factory', bodyRequired: false),
                  ),
                  action(
                    'طلب تعديل من المصنع',
                    Icons.edit_note_rounded,
                    AppColors.classicWarning(isDark),
                    () => entry('Change', seat: 'Factory'),
                  ),
                ],
                if (mBool(actions['canCloseProduction'])) ...[
                  action(
                    'اعتماد مبدئي للإنتاج',
                    Icons.verified_rounded,
                    AppColors.classicSuccess(isDark),
                    () => entry('Preliminary',
                        seat: 'Production', bodyRequired: false),
                  ),
                  action(
                    'طلب تعديل من الإنتاج',
                    Icons.edit_note_rounded,
                    AppColors.classicWarning(isDark),
                    () => entry('Change', seat: 'Production'),
                  ),
                ],
                if (mBool(actions['canInquire'])) ...[
                  action(
                    'استفسار للمبيعات',
                    Icons.help_outline_rounded,
                    AppColors.classicInfo(isDark),
                    () => entry('Inquiry', target: 'Sales'),
                  ),
                  action(
                    'استفسار للتصميم',
                    Icons.help_outline_rounded,
                    AppColors.classicInfo(isDark),
                    () => entry('Inquiry', target: 'Design'),
                  ),
                ],
                if (mBool(actions['canNote']))
                  action('ملاحظة', Icons.note_alt_rounded,
                      AppColors.classicInfo(isDark), () => entry('Note')),
                if (mBool(actions['canComment']))
                  action(
                      'تعليق',
                      Icons.comment_rounded,
                      AppColors.classicInfo(isDark),
                      () => entry('Comment')),
                if (mBool(actions['canClientApprove']))
                  action(
                    'وافق العميل',
                    Icons.thumb_up_alt_rounded,
                    AppColors.classicSuccess(isDark),
                    () => entry('ClientApproved', bodyRequired: false),
                  ),
                if (mBool(actions['canClientChange']))
                  action(
                    'طلب العميل تعديلًا',
                    Icons.edit_note_rounded,
                    AppColors.classicWarning(isDark),
                    () => entry('ClientChange'),
                  ),
                if (mBool(actions['canReopen']) ||
                    mBool(actions['canReopenClosed']))
                  action(
                    'إعادة المراجعة لمهندس التنفيذ',
                    Icons.replay_circle_filled_rounded,
                    AppColors.classicWarning(isDark),
                    _reopenReview,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _reopenReview() async {
    String? reason;
    if (mBool(_review['closed'])) {
      reason = await _textDialog(
        title: 'إعادة المراجعة لمهندس التنفيذ',
        hint: 'سبب إعادة المراجعة بعد الإغلاق',
        action: 'إعادة المراجعة',
      );
      if (reason == null || !mounted) return;
    }
    await _reviewAction(
      () => _module.reopenReview(_reviewInvoiceId!, reason: reason),
      'أُعيدت المراجعة لمهندس التنفيذ',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final phone = mStr(_customer['phone']);
    final invoiceOptions = <int, String>{};
    for (final card in _products) {
      for (final invoice in mList(card['invoices'])) {
        invoiceOptions[mInt(invoice['transactionId'])] =
            mStr(invoice['number'], '#${mInt(invoice['transactionId'])}');
      }
    }
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(context, title: 'الجوب أوردر'),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          children: [
            mAnchor(
              context,
              icon: Icons.assignment_rounded,
              title: mStr(_customer['partyName'], 'ملف العميل'),
              subtitle: phone.isEmpty ? 'لا يوجد هاتف مسجل' : phone,
              trailing: phone.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'نسخ رقم الهاتف',
                      icon: Icon(
                        Icons.copy_rounded,
                        color: AppColors.classicText(true),
                      ),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: phone));
                        if (context.mounted) {
                          jsSnack(context, 'تم نسخ رقم الهاتف');
                        }
                      },
                    ),
            ),
            const SizedBox(height: 12),
            _topBar(isDark),
            const SizedBox(height: 12),
            if (_context.isNotEmpty) ...[
              _seatsCard(isDark),
              const SizedBox(height: 12),
              _reviewSection(isDark),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: MStatTile(
                    icon: Icons.chair_rounded,
                    count: _products.length,
                    label: 'كل المنتجات',
                    color: AppColors.classicInfo(isDark),
                    selected: _statusFilter == 'all',
                    onTap: () => setState(() => _statusFilter = 'all'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MStatTile(
                    icon: Icons.verified_rounded,
                    count: _count((c) => mBool(c['isPriced'])),
                    label: 'تم التسعير',
                    color: AppColors.classicSuccess(isDark),
                    selected: _statusFilter == 'priced',
                    onTap: () => setState(() => _statusFilter = 'priced'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MStatTile(
                    icon: Icons.hourglass_top_rounded,
                    count: _count((c) =>
                        !mBool(c['isPriced']) && !mBool(c['cannotPrice'])),
                    label: 'لم يتم التسعير',
                    color: AppColors.classicWarning(isDark),
                    selected: _statusFilter == 'unpriced',
                    onTap: () => setState(() => _statusFilter = 'unpriced'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MStatTile(
                    icon: Icons.block_rounded,
                    count: _count((c) => mBool(c['cannotPrice'])),
                    label: 'لا يمكن التسعير',
                    color: AppColors.classicError(isDark),
                    selected: _statusFilter == 'cannot',
                    onTap: () => setState(() => _statusFilter = 'cannot'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            MSearchBar(
              controller: _search,
              hint: 'بحث باسم المنتج',
              onChanged: (_) => setState(() {}),
              onSearch: () => setState(() {}),
            ),
            if (invoiceOptions.isNotEmpty) ...[
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    MChip(
                      label: 'كل الفواتير',
                      active: _invoiceFilter == 'all',
                      onTap: () => setState(() => _invoiceFilter = 'all'),
                    ),
                    const SizedBox(width: 8),
                    MChip(
                      label: 'بدون فاتورة',
                      active: _invoiceFilter == 'none',
                      onTap: () => setState(() => _invoiceFilter = 'none'),
                    ),
                    for (final entry in invoiceOptions.entries) ...[
                      const SizedBox(width: 8),
                      MChip(
                        label: 'فاتورة ${entry.value}',
                        active: _invoiceFilter == '${entry.key}',
                        onTap: () =>
                            setState(() => _invoiceFilter = '${entry.key}'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    MChip(
                      label: 'كل حالات التسليم',
                      active: _deliveryFilter == 'all',
                      onTap: () => setState(() => _deliveryFilter = 'all'),
                    ),
                    const SizedBox(width: 8),
                    MChip(
                      label: 'غير مسلمة',
                      active: _deliveryFilter == 'notDelivered',
                      onTap: () =>
                          setState(() => _deliveryFilter = 'notDelivered'),
                    ),
                    const SizedBox(width: 8),
                    MChip(
                      label: 'مسلمة جزئيًا',
                      active: _deliveryFilter == 'partial',
                      onTap: () => setState(() => _deliveryFilter = 'partial'),
                    ),
                    const SizedBox(width: 8),
                    MChip(
                      label: 'مسلمة بالكامل',
                      active: _deliveryFilter == 'delivered',
                      onTap: () =>
                          setState(() => _deliveryFilter = 'delivered'),
                    ),
                    const SizedBox(width: 8),
                    MChip(
                      label: 'متأخرة',
                      active: _deliveryFilter == 'late',
                      onTap: () => setState(() => _deliveryFilter = 'late'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              AppEmpty(
                message: _error!,
                icon: Icons.cloud_off_rounded,
                refreshLabel: 'إعادة المحاولة',
                onRefresh: _load,
              )
            else if (filtered.isEmpty)
              const AppEmpty(
                message: 'لا توجد منتجات مطابقة للمرشحات',
                icon: Icons.search_off_rounded,
              )
            else ...[
              Text(
                'المنتجات المعروضة: ${filtered.length} من ${_products.length}',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 10),
              for (final card in filtered) ...[
                _productCard(card),
                const SizedBox(height: 12),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
