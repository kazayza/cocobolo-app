import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/misc_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'misc_common.dart';

/// إدارة سلف العملاء — مرآة CustomerAdvances في بلازور:
/// إضافة دفعة مقدمة وحذف غير المطبقة على فاتورة.
class ClientAdvancesScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? initialPartyId;
  final String? initialPartyName;

  const ClientAdvancesScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialPartyId,
    this.initialPartyName,
  });

  @override
  State<ClientAdvancesScreen> createState() => _ClientAdvancesScreenState();
}

class _ClientAdvancesScreenState extends State<ClientAdvancesScreen> {
  final MiscService _service = MiscService.instance;
  final PermissionService _permissions = PermissionService();
  final TextEditingController _search = TextEditingController();

  bool _searching = false;
  bool _loadingAdvances = false;
  bool _busy = false;
  String? _error;

  List<Map<String, dynamic>> _clients = [];
  Map<String, dynamic>? _selectedClient;
  List<Map<String, dynamic>> _advances = [];

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  int _partyId(Map<String, dynamic> client) =>
      xInt(client['PartyID'] ?? client['PartyId'] ?? client['id']);

  String _partyName(Map<String, dynamic> client) {
    final name = xStr(
      client['PartyName'] ?? client['Name'] ?? client['name'],
    );
    return name.isEmpty ? 'عميل' : name;
  }

  @override
  void initState() {
    super.initState();
    final initialId = widget.initialPartyId;
    if (initialId != null && initialId > 0) {
      _selectedClient = {
        'PartyID': initialId,
        'PartyName': widget.initialPartyName ?? 'العميل المختار',
      };
      _loadAdvances();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _searchClients() async {
    final q = _search.text.trim();
    if (q.length < 2) {
      xSnack(context, 'اكتب حرفين على الأقل للبحث عن عميل', error: true);
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final clients = await _service.searchClients(q);
      if (!mounted) return;
      setState(() {
        _clients = clients;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _selectClient(Map<String, dynamic> client) async {
    setState(() {
      _selectedClient = client;
      _advances = [];
    });
    await _loadAdvances();
  }

  Future<void> _loadAdvances() async {
    final client = _selectedClient;
    if (client == null) return;
    setState(() {
      _loadingAdvances = true;
      _error = null;
    });
    try {
      final advances = await _service.clientAdvances(_partyId(client));
      if (!mounted) return;
      setState(() {
        _advances = advances;
        _loadingAdvances = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingAdvances = false;
        _error = e.toString();
      });
    }
  }

  double get _availableTotal => _advances
      .where((advance) => !xBool(advance['IsApplied']))
      .fold<double>(
        0,
        (sum, advance) =>
            sum +
            (xNum(advance['RemainingAmount']) > 0
                ? xNum(advance['RemainingAmount'])
                : xNum(advance['ChargeAmount'])),
      );

  double get _appliedTotal => _advances
      .where((advance) => xBool(advance['IsApplied']))
      .fold<double>(
        0,
        (sum, advance) => sum + xNum(advance['ChargeAmount']),
      );

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final selected = _selectedClient;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.clientAdvances),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: xAppBar(
        context,
        title: 'سلف العملاء',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: selected == null ? null : _loadAdvances,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: selected == null ? _searchClients : _loadAdvances,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            xAnchor(
              icon: Icons.savings_rounded,
              title: selected == null
                  ? 'الدفعات المقدمة للعملاء'
                  : _partyName(selected),
              subtitle: selected == null
                  ? 'ابحث عن العميل لعرض سلفه وإدارتها'
                  : 'متاح ${xMoney(_availableTotal)} — '
                      'مطبق ${xMoney(_appliedTotal)}',
            ),
            const SizedBox(height: 12),
            xCard(
              context,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  xSectionTitle(
                    context,
                    title: 'اختيار العميل',
                    icon: Icons.person_search_rounded,
                  ),
                  const SizedBox(height: 12),
                  AppSearchField(
                    controller: _search,
                    hint: 'ابحث باسم العميل أو هاتفه',
                    onSubmitted: (_) => _searchClients(),
                  ),
                  const SizedBox(height: 10),
                  GoldButton(
                    label: _searching ? 'جارٍ البحث…' : 'بحث العملاء',
                    icon: Icons.search_rounded,
                    onPressed: _searching ? null : _searchClients,
                  ),
                  if (_clients.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    for (final client in _clients) ...[
                      _clientRow(client, isDark),
                      const SizedBox(height: 8),
                    ],
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: AppError(
                  message: _error!,
                  onRetry:
                      selected == null ? _searchClients : _loadAdvances,
                ),
              )
            else if (selected == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppEmpty(
                  message: 'لم يُختر عميل بعد',
                  hint: 'ابحث ثم اختر العميل لعرض دفعاته المقدمة',
                  icon: Icons.savings_rounded,
                ),
              )
            else if (_loadingAdvances)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل سلف العميل…'),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: XStatTile(
                      label: 'المتاح',
                      value: xMoney(_availableTotal),
                      icon: Icons.account_balance_wallet_rounded,
                      color: AppColors.classicSuccess(isDark),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: XStatTile(
                      label: 'المطبق على فواتير',
                      value: xMoney(_appliedTotal),
                      icon: Icons.receipt_long_rounded,
                      color: AppColors.classicInfo(isDark),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_advances.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: AppEmpty(
                    message: 'لا توجد سلف لهذا العميل',
                    hint: 'يمكن إضافة دفعة مقدمة من الزر بالأسفل',
                    icon: Icons.savings_rounded,
                    onRefresh: _loadAdvances,
                  ),
                )
              else
                for (final advance in _advances) ...[
                  _advanceCard(advance, isDark),
                  const SizedBox(height: 10),
                ],
            ],
          ],
        ),
      ),
      floatingActionButton: selected != null && _permissions.canAddAdvance
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              icon: const Icon(Icons.add_card_rounded),
              label: Text(
                'دفعة مقدمة',
                style: xStyle(size: 13.5, weight: FontWeight.w800),
              ),
              onPressed: _busy ? null : _addAdvanceSheet,
            )
          : null,
    );
  }

  Widget _clientRow(Map<String, dynamic> client, bool isDark) {
    final selected = _selectedClient != null &&
        _partyId(_selectedClient!) == _partyId(client);
    return Container(
      decoration: BoxDecoration(
        color: selected
            ? AppColors.classicGold(isDark).withValues(alpha: 0.14)
            : AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? AppColors.classicGold(isDark)
              : AppColors.classicBorder(isDark),
        ),
      ),
      child: ListTile(
        onTap: () => _selectClient(client),
        leading: Icon(
          Icons.person_rounded,
          color: AppColors.classicGold(isDark),
        ),
        title: Text(
          _partyName(client),
          style: xStyle(
            size: 13.5,
            weight: FontWeight.w800,
            color: AppColors.classicText(isDark),
          ),
        ),
        subtitle: xStr(client['Phone'] ?? client['Mobile']).isEmpty
            ? null
            : Text(
                xStr(client['Phone'] ?? client['Mobile']),
                style: xStyle(
                  size: 11.5,
                  color: AppColors.classicText2(isDark),
                ),
              ),
        trailing: selected
            ? Icon(
                Icons.check_circle_rounded,
                color: AppColors.classicSuccess(isDark),
              )
            : null,
      ),
    );
  }

  Widget _advanceCard(Map<String, dynamic> advance, bool isDark) {
    final applied = xBool(advance['IsApplied']);
    final remaining = xNum(advance['RemainingAmount']);
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  xStr(advance['ChargeDescription'], 'دفعة مقدمة'),
                  style: xStyle(
                    size: 15,
                    weight: FontWeight.w800,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
              StatusBadge(
                label: applied ? 'مطبقة' : 'متاحة',
                color: applied
                    ? AppColors.classicInfo(isDark)
                    : AppColors.classicSuccess(isDark),
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          xInfoLine(
            context,
            icon: Icons.payments_rounded,
            label: 'المبلغ',
            value: xMoney(advance['ChargeAmount']),
          ),
          if (!applied && remaining > 0)
            xInfoLine(
              context,
              icon: Icons.account_balance_wallet_rounded,
              label: 'المتبقي',
              value: xMoney(remaining),
            ),
          xInfoLine(
            context,
            icon: Icons.schedule_rounded,
            label: 'التاريخ',
            value: xDateTimeText(advance['CreatedAt']),
          ),
          if (applied)
            xInfoLine(
              context,
              icon: Icons.receipt_rounded,
              label: 'طُبقت على',
              value: xStr(
                advance['AppliedToReferenceNumber'],
                'فاتورة #${xInt(advance['AppliedToTransactionId'])}',
              ),
            ),
          if (xStr(advance['Notes']).isNotEmpty)
            xInfoLine(
              context,
              icon: Icons.notes_rounded,
              label: 'ملاحظات',
              value: xStr(advance['Notes']),
            ),
          if (xStr(advance['CreatedBy']).isNotEmpty)
            xInfoLine(
              context,
              icon: Icons.person_rounded,
              label: 'سجلها',
              value: xStr(advance['CreatedBy']),
            ),
          if (!applied && _permissions.canDeleteAdvance) ...[
            const SizedBox(height: 10),
            XActionButton(
              label: 'حذف الدفعة',
              icon: Icons.delete_outline_rounded,
              color: AppColors.classicError(isDark),
              busy: _busy,
              onTap: () => _deleteAdvance(advance),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _addAdvanceSheet() async {
    final client = _selectedClient;
    if (client == null) return;
    final amount = TextEditingController();
    final notes = TextEditingController();
    var description = 'دفعة مقدمة';
    var saving = false;

    await xSheet<void>(
      context,
      title: 'دفعة مقدمة — ${_partyName(client)}',
      body: (setSheet) {
        final isDark = _isDark;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            XTextField(
              label: 'المبلغ',
              controller: amount,
              requiredMark: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              hint: 'مثال: 5000',
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'وصف الدفعة',
              value: description,
              options: const [
                ('رسوم معاينة', 'رسوم معاينة'),
                ('عربون', 'عربون'),
                ('دفعة مقدمة', 'دفعة مقدمة'),
              ],
              onChanged: (value) =>
                  setSheet(() => description = value ?? 'دفعة مقدمة'),
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'ملاحظات',
              controller: notes,
              maxLines: 3,
            ),
            const SizedBox(height: 8),
            Text(
              'ستُسجل حركة قبض في الخزينة الافتراضية كما في الويب، '
              'وتبقى الدفعة متاحة للتطبيق على فاتورة لاحقة.',
              style: xStyle(
                size: 12,
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 14),
            GoldButton(
              label: 'تسجيل الدفعة المقدمة',
              icon: Icons.save_rounded,
              onPressed: saving
                  ? null
                  : () async {
                      final value = double.tryParse(
                        amount.text.trim().replaceAll(',', ''),
                      );
                      if (value == null || value <= 0) {
                        xSnack(context, 'المبلغ يجب أن يكون أكبر من صفر.',
                            error: true);
                        return;
                      }
                      setSheet(() => saving = true);
                      setState(() => _busy = true);
                      try {
                        final result = await _service.addClientAdvance(
                          _partyId(client),
                          amount: value,
                          description: description,
                          notes: notes.text.trim(),
                        );
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        xSnack(
                          context,
                          xStr(result['message'],
                              'تم تسجيل الدفعة المقدمة بنجاح.'),
                        );
                        await _loadAdvances();
                      } catch (e) {
                        if (context.mounted) {
                          xSnack(context, e.toString(), error: true);
                        }
                        setSheet(() => saving = false);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteAdvance(Map<String, dynamic> advance) async {
    final client = _selectedClient;
    if (client == null) return;
    final confirmed = await xConfirm(
      context,
      title: 'حذف الدفعة المقدمة',
      message:
          'سيُحذف «${xStr(advance['ChargeDescription'], 'دفعة مقدمة')}» '
          'بقيمة ${xMoney(advance['ChargeAmount'])} مع حركة الخزينة المرتبطة بها.',
      confirmLabel: 'حذف الدفعة',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _service.deleteClientAdvance(
        _partyId(client),
        xInt(advance['ChargeID'] ?? advance['ChargeId']),
      );
      if (!mounted) return;
      xSnack(context, xStr(result['message'], 'تم حذف الدفعة'));
      await _loadAdvances();
    } catch (e) {
      if (mounted) xSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
