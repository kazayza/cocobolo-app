import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/maintenance_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'maintenance_common.dart';

/// إنشاء أمر صيانة — من بحث عميل ثم اختيار فاتورة بيع ومنتج
/// منها، أو من شكوى مرتبطة بفاتورة. لا رقم فاتورة مكتوب أبدًا
/// (قرار المالك). الموعد الافتراضي الإنشاء + 7 أيام ويقبل
/// التغيير. يعيد رقم الأمر المنشأ لمن فتحه.
class MaintenanceCreateScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// وضع الشكوى: رقمها وموضوعها واسم عميلها إن عُرفوا.
  final int? complaintId;
  final String? complaintSubject;
  final String? complaintClientName;

  const MaintenanceCreateScreen({
    super.key,
    required this.userId,
    required this.username,
    this.complaintId,
    this.complaintSubject,
    this.complaintClientName,
  });

  @override
  State<MaintenanceCreateScreen> createState() =>
      _MaintenanceCreateScreenState();
}

class _MaintenanceCreateScreenState extends State<MaintenanceCreateScreen> {
  final MaintenanceService _service = MaintenanceService();
  final TextEditingController _clientSearch = TextEditingController();
  final TextEditingController _issue = TextEditingController();

  DateTime _dueDate = DateTime.now().add(const Duration(days: 7));
  bool _busy = false;
  bool _searching = false;
  bool _loadingInvoices = false;
  String? _error;

  List<Map<String, dynamic>> _clients = [];
  Map<String, dynamic>? _client;
  List<Map<String, dynamic>> _invoices = [];
  Map<String, dynamic>? _invoice;
  int? _detailId;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _fromComplaint => widget.complaintId != null;

  @override
  void initState() {
    super.initState();
    if (_fromComplaint && (widget.complaintSubject ?? '').trim().isNotEmpty) {
      _issue.text = widget.complaintSubject!.trim();
    }
  }

  @override
  void dispose() {
    _clientSearch.dispose();
    _issue.dispose();
    super.dispose();
  }

  Future<void> _searchClients() async {
    final term = _clientSearch.text.trim();
    if (term.length < 2) {
      setState(() => _error = 'اكتب حرفين على الأقل من اسم العميل أو هاتفه');
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final clients = await _service.searchClients(term);
      if (!mounted) return;
      setState(() {
        _clients = clients;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _searching = false;
      });
    }
  }

  Future<void> _pickClient(Map<String, dynamic> client) async {
    setState(() {
      _client = client;
      _invoice = null;
      _detailId = null;
      _invoices = [];
      _loadingInvoices = true;
      _error = null;
    });
    try {
      final invoices =
          await _service.clientInvoices(mInt(client['partyId']));
      if (!mounted) return;
      setState(() {
        _invoices = invoices;
        _loadingInvoices = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingInvoices = false;
      });
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final issue = _issue.text.trim();
    if (issue.isEmpty) {
      setState(() => _error = 'اكتب وصف العيب');
      return;
    }
    if (!_fromComplaint && _invoice == null) {
      setState(() => _error = 'ابحث عن العميل واختر فاتورة بيع له أولًا');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = _fromComplaint
          ? await _service.createFromComplaint(
              complaintId: widget.complaintId!,
              issue: issue,
              dueDate: mApiDate(_dueDate),
            )
          : await _service.createOrder(
              transactionId: mInt(_invoice!['transactionId']),
              transactionDetailId: _detailId,
              issue: issue,
              dueDate: mApiDate(_dueDate),
            );
      if (!mounted) return;
      mSnack(context, mStr(data['message'], 'أُنشئ أمر الصيانة'));
      Navigator.pop(context, mInt(data['maintenanceId']));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(context, title: 'أمر صيانة جديد'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          mAnchor(
            context,
            icon: Icons.build_circle_rounded,
            title: _fromComplaint ? 'أمر صيانة من الشكوى' : 'أمر صيانة جديد',
            subtitle: _fromComplaint
                ? 'يُحمَّل الأمر على فاتورة الشكوى — الموعد الافتراضي بعد 7 أيام'
                : 'ابحث عن العميل ثم اختر فاتورته ومنتجه — لا رقم فاتورة مكتوب',
          ),
          const SizedBox(height: 12),
          if (_error != null) ...[
            AppError(
              message: _error!,
              retryLabel: 'إخفاء',
              onRetry: () => setState(() => _error = null),
            ),
            const SizedBox(height: 12),
          ],
          if (_fromComplaint)
            MaintSection(
              title: 'الشكوى',
              icon: Icons.report_problem_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  mInfoLine(context, isDark, 'رقم الشكوى',
                      '#${widget.complaintId}'),
                  if ((widget.complaintClientName ?? '').trim().isNotEmpty)
                    mInfoLine(context, isDark, 'العميل',
                        widget.complaintClientName!.trim()),
                  if ((widget.complaintSubject ?? '').trim().isNotEmpty)
                    mInfoLine(context, isDark, 'الموضوع',
                        widget.complaintSubject!.trim()),
                ],
              ),
            )
          else
            _clientSection(isDark),
          const SizedBox(height: 12),
          MaintSection(
            title: 'وصف العيب والموعد',
            icon: Icons.edit_note_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MTextField(
                  label: 'وصف العيب',
                  controller: _issue,
                  hint: 'ما العيب المطلوب إصلاحه؟',
                  maxLines: 3,
                  requiredMark: true,
                ),
                const SizedBox(height: 12),
                MDateField(
                  label: 'موعد الحل (الافتراضي بعد 7 أيام)',
                  value: _dueDate,
                  onChanged: (value) {
                    if (value != null) setState(() => _dueDate = value);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GoldButton(
            label: _busy ? 'جارٍ الإنشاء…' : 'إنشاء أمر الصيانة',
            icon: Icons.build_circle_rounded,
            onPressed: _busy ? null : _submit,
          ),
        ],
      ),
    );
  }

  Widget _clientSection(bool isDark) {
    final textTheme = Theme.of(context).textTheme;
    return MaintSection(
      title: 'العميل والفاتورة',
      icon: Icons.person_search_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MSearchBar(
            controller: _clientSearch,
            hint: 'اسم العميل أو رقم هاتفه…',
            onChanged: (_) => setState(() {}),
            onSearch: _searchClients,
          ),
          if (_searching) ...[
            const SizedBox(height: 12),
            const AppLoading(message: 'جارٍ بحث العملاء…'),
          ] else if (_clients.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final client in _clients) ...[
              _pickRow(
                isDark,
                title: mStr(client['partyName'], 'عميل'),
                subtitle: [
                  if (mStr(client['phone']).isNotEmpty) mStr(client['phone']),
                  '${mInt(client['saleInvoicesCount'])} فاتورة بيع',
                ].join(' — '),
                selected:
                    mInt(_client?['partyId']) == mInt(client['partyId']),
                onTap: () => _pickClient(client),
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (_client != null) ...[
            const SizedBox(height: 6),
            Text(
              'فواتير بيع ${mStr(_client!['partyName'], 'العميل')} — اختر واحدة',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            if (_loadingInvoices)
              const AppLoading(message: 'جارٍ تحميل الفواتير…')
            else if (_invoices.isEmpty)
              Text(
                'لا فواتير بيع لهذا العميل',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 13,
                ),
              )
            else
              for (final invoice in _invoices) ...[
                _invoiceBlock(isDark, invoice),
                const SizedBox(height: 8),
              ],
          ],
        ],
      ),
    );
  }

  Widget _invoiceBlock(bool isDark, Map<String, dynamic> invoice) {
    final selected =
        mInt(_invoice?['transactionId']) == mInt(invoice['transactionId']);
    final products = mList(invoice['products']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pickRow(
          isDark,
          title: 'فاتورة ${mStr(invoice['referenceNumber'], '—')}',
          subtitle: 'بتاريخ ${mDate(invoice['transactionDate'])}'
              '${products.isEmpty ? '' : ' — ${products.length} منتج'}',
          selected: selected,
          onTap: () => setState(() {
            _invoice = invoice;
            _detailId = null;
          }),
        ),
        if (selected && products.isNotEmpty) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _pickRow(
                  isDark,
                  title: 'الفاتورة كلها (بلا منتج بعينه)',
                  subtitle: '',
                  selected: _detailId == null,
                  onTap: () => setState(() => _detailId = null),
                ),
                for (final product in products) ...[
                  const SizedBox(height: 8),
                  _pickRow(
                    isDark,
                    title: mStr(product['productName'], 'منتج'),
                    subtitle: 'الكمية ${mQty(product['quantity'])}',
                    selected: _detailId == mInt(product['detailId']),
                    onTap: () =>
                        setState(() => _detailId = mInt(product['detailId'])),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _pickRow(
    bool isDark, {
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final gold = AppColors.classicGold(isDark);
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? gold.withValues(alpha: isDark ? 0.16 : 0.12)
                : AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: selected
                  ? gold.withValues(alpha: 0.6)
                  : AppColors.classicBorder(isDark),
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.circle_outlined,
                size: 19,
                color: selected ? gold : AppColors.classicHint(isDark),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
