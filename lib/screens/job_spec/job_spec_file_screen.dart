import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_spec_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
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
  bool get _canSeeCost => mBool(_perms['canSeeCost']);
  bool get _canAsk => mBool(_perms['canAsk']);
  bool get _canAnswer => mBool(_perms['canAnswer']);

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
          fromFactory: fromFactory, text: text),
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
        ],
      ),
    );
  }

  Widget _pieceRow(Map<String, dynamic> piece) {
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
              ],
            ),
          ),
        ],
      ),
    );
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
          for (final piece in pieces) _pieceRow(piece),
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
            if (_canPrice && (needsReply || cannotPrice))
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
            if (_canPrice &&
                (needsReply || mBool(card['hasOpenChangeRequest'])))
              SizedBox(
                width: 190,
                child: MActionButton(
                  label: 'اقتراح بديل',
                  icon: Icons.swap_horiz_rounded,
                  color: AppColors.classicInfo(isDark),
                  onTap: () => _openAlternative(card),
                ),
              ),
            if (_canPrice && (needsReply || cannotPrice))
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
