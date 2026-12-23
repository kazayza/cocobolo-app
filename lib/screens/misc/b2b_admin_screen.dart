import 'package:flutter/material.dart';

import '../../core/arabic_search.dart';
import '../../services/app_colors.dart';
import '../../services/misc_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'misc_common.dart';

/// إدارة B2B — طلبات العملاء ومستخدمو البوابة فقط، كما في
/// شاشات إدارة بلازور. بوابة العميل نفسها خارج النطاق
/// (قرار منتج مؤجل في ملف الفجوات).
class B2bAdminScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// رقم طلب يُفتح مباشرة عند القدوم من إشعار.
  final int? initialRequestId;

  const B2bAdminScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialRequestId,
  });

  @override
  State<B2bAdminScreen> createState() => _B2bAdminScreenState();
}

class _B2bAdminScreenState extends State<B2bAdminScreen> {
  final MiscService _service = MiscService.instance;
  final TextEditingController _search = TextEditingController();

  String _tab = 'requests';
  String? _statusFilter;
  bool _loading = true;
  String? _error;
  bool _busy = false;

  Map<String, dynamic> _dashboard = {};
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _portalUsers = [];
  bool _initialOpened = false;

  static const Map<String, String> _typeText = {
    'Quotation': 'طلب عرض سعر',
    'Reorder': 'إعادة طلب',
    'PaymentProof': 'إثبات دفع',
    'Support': 'دعم / استفسار',
  };

  static const Map<String, String> _statusText = {
    'New': 'جديد',
    'UnderReview': 'قيد المراجعة',
    'Converted': 'تم التحويل',
    'Closed': 'مغلق',
    'Rejected': 'مرفوض',
  };

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.b2bDashboard(),
        _service.b2bRequests(status: _statusFilter),
        _service.b2bPortalUsers(),
      ]);
      if (!mounted) return;
      setState(() {
        _dashboard = results[0] as Map<String, dynamic>;
        _requests = results[1] as List<Map<String, dynamic>>;
        _portalUsers = results[2] as List<Map<String, dynamic>>;
        _loading = false;
      });
      final initialId = widget.initialRequestId;
      if (!_initialOpened && initialId != null && initialId > 0) {
        _initialOpened = true;
        _openRequest(initialId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  List<Map<String, dynamic>> get _visibleRequests {
    final q = _search.text.trim();
    if (q.isEmpty) return _requests;
    return _requests.where((r) {
      return containsArabic(xStr(r['PartyName']), q) ||
          containsArabic(xStr(r['Notes']), q) ||
          containsArabic(xStr(r['RequestedContactName']), q) ||
          containsArabic(xStr(r['RequestedContactPhone']), q);
    }).toList();
  }

  List<Map<String, dynamic>> get _visibleUsers {
    final q = _search.text.trim();
    if (q.isEmpty) return _portalUsers;
    return _portalUsers.where((u) {
      return containsArabic(xStr(u['FullName']), q) ||
          containsArabic(xStr(u['PartyName']), q) ||
          containsArabic(xStr(u['UserName']), q) ||
          containsArabic(xStr(u['Mobile']), q);
    }).toList();
  }

  Color _statusColor(String status) {
    final isDark = _isDark;
    return switch (status) {
      'New' => AppColors.classicInfo(isDark),
      'UnderReview' => AppColors.classicWarning(isDark),
      'Converted' => AppColors.classicSuccess(isDark),
      'Rejected' => AppColors.classicError(isDark),
      _ => AppColors.classicText2(isDark),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.b2bAdmin),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: xAppBar(
        context,
        title: 'إدارة B2B',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            xAnchor(
              icon: Icons.business_center_rounded,
              title: 'طلبات B2B ومستخدمو البوابة',
              subtitle: _loading
                  ? 'جارٍ تحميل بيانات B2B…'
                  : '${xInt(_dashboard['TotalRequests'])} طلب — '
                      '${xInt(_dashboard['ActivePortalUsers'])} حساب بوابة نشط',
            ),
            const SizedBox(height: 12),
            if (!_loading && _error == null) ...[
              _statsRow(isDark),
              const SizedBox(height: 12),
            ],
            XSegmented(
              options: const [
                ('requests', 'الطلبات', Icons.assignment_rounded),
                ('users', 'مستخدمو البوابة', Icons.people_rounded),
              ],
              value: _tab,
              onChanged: (value) => setState(() => _tab = value),
            ),
            const SizedBox(height: 12),
            AppSearchField(
              controller: _search,
              hint: _tab == 'requests'
                  ? 'ابحث باسم العميل أو الهاتف أو الملاحظات'
                  : 'ابحث باسم المستخدم أو العميل',
              onChanged: (_) => setState(() {}),
            ),
            if (_tab == 'requests') ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    XChip(
                      label: 'الكل',
                      active: _statusFilter == null,
                      onTap: () {
                        setState(() => _statusFilter = null);
                        _load();
                      },
                    ),
                    for (final entry in _statusText.entries) ...[
                      const SizedBox(width: 8),
                      XChip(
                        label: entry.value,
                        active: _statusFilter == entry.key,
                        onTap: () {
                          setState(() => _statusFilter = entry.key);
                          _load();
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل بيانات B2B…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (_tab == 'requests')
              ..._requestCards(isDark)
            else
              ..._userCards(isDark),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.navy,
        icon: Icon(
          _tab == 'requests'
              ? Icons.add_business_rounded
              : Icons.person_add_rounded,
        ),
        label: Text(
          _tab == 'requests' ? 'طلب نيابة عن عميل' : 'حساب بوابة',
          style: xStyle(size: 13.5, weight: FontWeight.w800),
        ),
        onPressed: _busy
            ? null
            : () => _tab == 'requests'
                ? _createRequestSheet()
                : _portalUserSheet(),
      ),
    );
  }

  Widget _statsRow(bool isDark) {
    final tiles = <(String, String, IconData, Color)>[
      (
        'جديدة',
        '${xInt(_dashboard['NewRequests'])}',
        Icons.fiber_new_rounded,
        AppColors.classicInfo(isDark),
      ),
      (
        'قيد المراجعة',
        '${xInt(_dashboard['UnderReviewRequests'])}',
        Icons.rate_review_rounded,
        AppColors.classicWarning(isDark),
      ),
      (
        'تم التحويل',
        '${xInt(_dashboard['ConvertedRequests'])}',
        Icons.swap_horiz_rounded,
        AppColors.classicSuccess(isDark),
      ),
      (
        'حسابات نشطة',
        '${xInt(_dashboard['ActivePortalUsers'])}',
        Icons.verified_user_rounded,
        AppColors.classicGold(isDark),
      ),
    ];
    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: XStatTile(
              label: tiles[i].$1,
              value: tiles[i].$2,
              icon: tiles[i].$3,
              color: tiles[i].$4,
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _requestCards(bool isDark) {
    final rows = _visibleRequests;
    if (rows.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: AppEmpty(
            message: 'لا توجد طلبات مطابقة',
            hint: 'جرّب تغيير البحث أو الحالة',
            icon: Icons.assignment_rounded,
            onRefresh: _load,
          ),
        ),
      ];
    }
    return [
      for (final r in rows) ...[
        xCard(
          context,
          onTap: () => _openRequest(xInt(r['RequestId'])),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      xStr(r['PartyName'], 'عميل'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: xStyle(
                        size: 15,
                        weight: FontWeight.w800,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ),
                  StatusBadge(
                    label: _statusText[xStr(r['Status'])] ??
                        xStr(r['Status'], '—'),
                    color: _statusColor(xStr(r['Status'])),
                    small: true,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              xInfoLine(
                context,
                icon: Icons.category_rounded,
                label: 'النوع',
                value:
                    '${_typeText[xStr(r['RequestType'])] ?? xStr(r['RequestType'])}'
                    ' — طلب #${xInt(r['RequestId'])}',
              ),
              xInfoLine(
                context,
                icon: Icons.schedule_rounded,
                label: 'التاريخ',
                value: xDateTimeText(r['CreatedAt']),
              ),
              if (xStr(r['ResponsibleEmployeeName']).isNotEmpty)
                xInfoLine(
                  context,
                  icon: Icons.person_rounded,
                  label: 'المسؤول',
                  value: xStr(r['ResponsibleEmployeeName']),
                ),
              if (xInt(r['ItemsCount']) > 0)
                xInfoLine(
                  context,
                  icon: Icons.inventory_2_rounded,
                  label: 'البنود',
                  value: '${xInt(r['ItemsCount'])} بند',
                ),
              if (xStr(r['Notes']).isNotEmpty)
                xInfoLine(
                  context,
                  icon: Icons.notes_rounded,
                  label: 'ملاحظات',
                  value: xStr(r['Notes']),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ];
  }

  List<Widget> _userCards(bool isDark) {
    final rows = _visibleUsers;
    if (rows.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: AppEmpty(
            message: 'لا توجد حسابات بوابة مطابقة',
            hint: 'جرّب تغيير البحث',
            icon: Icons.people_rounded,
            onRefresh: _load,
          ),
        ),
      ];
    }
    return [
      for (final u in rows) ...[
        xCard(
          context,
          onTap: () => _portalUserSheet(existing: u),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      xStr(u['FullName'], 'مستخدم بوابة'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: xStyle(
                        size: 15,
                        weight: FontWeight.w800,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ),
                  StatusBadge(
                    label: xBool(u['IsActive']) ? 'نشط' : 'موقوف',
                    color: xBool(u['IsActive'])
                        ? AppColors.classicSuccess(isDark)
                        : AppColors.classicError(isDark),
                    small: true,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              xInfoLine(
                context,
                icon: Icons.business_rounded,
                label: 'العميل',
                value: xStr(u['PartyName'], '—'),
              ),
              xInfoLine(
                context,
                icon: Icons.alternate_email_rounded,
                label: 'اسم المستخدم',
                value: xStr(u['UserName'], '—'),
              ),
              if (xStr(u['Mobile']).isNotEmpty)
                xInfoLine(
                  context,
                  icon: Icons.phone_rounded,
                  label: 'الهاتف',
                  value: xStr(u['Mobile']),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (xBool(u['CanViewPrices']))
                    StatusBadge(
                      label: 'يرى الأسعار',
                      color: AppColors.classicInfo(isDark),
                      small: true,
                    ),
                  if (xBool(u['CanViewFinancials']))
                    StatusBadge(
                      label: 'يرى المالية',
                      color: AppColors.classicInfo(isDark),
                      small: true,
                    ),
                  if (xBool(u['CanRequestQuotation']))
                    StatusBadge(
                      label: 'يطلب عرض سعر',
                      color: AppColors.classicInfo(isDark),
                      small: true,
                    ),
                  if (xBool(u['CanUploadPaymentProof']))
                    StatusBadge(
                      label: 'يرفع إثبات دفع',
                      color: AppColors.classicInfo(isDark),
                      small: true,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: XActionButton(
                      label: 'تعديل الحساب',
                      icon: Icons.edit_rounded,
                      color: AppColors.classicGold(isDark),
                      onTap: () => _portalUserSheet(existing: u),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: XActionButton(
                      label: xBool(u['IsActive']) ? 'إيقاف' : 'تفعيل',
                      icon: xBool(u['IsActive'])
                          ? Icons.block_rounded
                          : Icons.check_circle_rounded,
                      color: xBool(u['IsActive'])
                          ? AppColors.classicError(isDark)
                          : AppColors.classicSuccess(isDark),
                      busy: _busy,
                      onTap: () => _toggleUser(u),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ];
  }

  Future<void> _toggleUser(Map<String, dynamic> user) async {
    final active = xBool(user['IsActive']);
    final confirmed = await xConfirm(
      context,
      title: active ? 'إيقاف حساب البوابة' : 'تفعيل حساب البوابة',
      message: active
          ? 'سيُمنع ${xStr(user['FullName'])} من دخول البوابة حتى إعادة التفعيل.'
          : 'سيتمكن ${xStr(user['FullName'])} من دخول البوابة من جديد.',
      confirmLabel: active ? 'إيقاف' : 'تفعيل',
      danger: active,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _service.b2bSetPortalUserActive(
        xInt(user['PortalUserId']),
        !active,
      );
      if (!mounted) return;
      xSnack(context, xStr(result['message'], 'تم تحديث حالة الحساب'));
      await _load();
    } catch (e) {
      if (mounted) xSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRequest(int id) async {
    if (id <= 0) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _B2bRequestDetailScreen(requestId: id),
      ),
    );
    if (mounted) _load();
  }

  // ── إنشاء طلب نيابة عن العميل ──────────────────────────────
  Future<void> _createRequestSheet() async {
    final partySearch = TextEditingController();
    final contactName = TextEditingController();
    final contactPhone = TextEditingController();
    final notes = TextEditingController();
    final productSearch = TextEditingController();
    final itemNotes = TextEditingController();
    final itemQty = TextEditingController(text: '1');

    var parties = <Map<String, dynamic>>[];
    var employees = <Map<String, dynamic>>[];
    var products = <Map<String, dynamic>>[];
    var portalUsers = <Map<String, dynamic>>[];
    int? partyId;
    int? portalUserId;
    int? responsibleId;
    int? productId;
    String requestType = 'Quotation';
    var loaded = false;
    var saving = false;
    final items = <Map<String, dynamic>>[];

    Future<void> loadLookups(StateSetter setSheet) async {
      try {
        final data = await _service.b2bLookups(
          search: partySearch.text.trim(),
          productSearch: productSearch.text.trim(),
          partyId: partyId,
        );
        parties = xList(data['parties']);
        employees = xList(data['employees']);
        products = xList(data['products']);
        portalUsers = xList(data['portalUsers']);
      } catch (_) {
        // القوائم تظهر فارغة عند فشل الجلب، والحفظ يتحقق خادميًا.
      }
      loaded = true;
      setSheet(() {});
    }

    await xSheet<void>(
      context,
      title: 'طلب B2B نيابة عن العميل',
      body: (setSheet) {
        if (!loaded) {
          loaded = true;
          loadLookups(setSheet);
        }
        final isDark = _isDark;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            XTextField(
              label: 'بحث العميل',
              controller: partySearch,
              hint: 'اكتب اسم العميل أو هاتفه ثم اضغط بحث',
            ),
            const SizedBox(height: 8),
            XActionButton(
              label: 'بحث العملاء والمنتجات',
              icon: Icons.search_rounded,
              color: AppColors.classicGold(isDark),
              onTap: () => loadLookups(setSheet),
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'العميل',
              value: partyId?.toString(),
              hint: 'اختر العميل أولًا',
              options: [
                for (final p in parties)
                  ('${xInt(p['Id'])}', xStr(p['Name'], 'عميل')),
              ],
              onChanged: (value) {
                partyId = int.tryParse(value ?? '');
                portalUserId = null;
                setSheet(() {});
                loadLookups(setSheet);
              },
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'نوع الطلب',
              value: requestType,
              options: [
                for (final entry in _typeText.entries)
                  (entry.key, entry.value),
              ],
              onChanged: (value) =>
                  setSheet(() => requestType = value ?? 'Quotation'),
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'مستخدم البوابة (اختياري)',
              value: portalUserId?.toString(),
              hint: 'بدون مستخدم بوابة',
              options: [
                for (final u in portalUsers)
                  ('${xInt(u['Id'])}', xStr(u['Name'], 'مستخدم')),
              ],
              onChanged: (value) =>
                  setSheet(() => portalUserId = int.tryParse(value ?? '')),
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'المسؤول (اختياري)',
              value: responsibleId?.toString(),
              hint: 'بدون مسؤول',
              options: [
                for (final e in employees)
                  ('${xInt(e['Id'])}', xStr(e['Name'], 'موظف')),
              ],
              onChanged: (value) =>
                  setSheet(() => responsibleId = int.tryParse(value ?? '')),
            ),
            const SizedBox(height: 12),
            XTextField(label: 'اسم جهة الاتصال', controller: contactName),
            const SizedBox(height: 12),
            XTextField(
              label: 'هاتف جهة الاتصال',
              controller: contactPhone,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'ملاحظات الطلب',
              controller: notes,
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            xSectionTitle(
              context,
              title: 'بنود الطلب',
              icon: Icons.inventory_2_rounded,
            ),
            const SizedBox(height: 10),
            XTextField(
              label: 'بحث المنتج',
              controller: productSearch,
              hint: 'اكتب اسم المنتج ثم اضغط بحث العملاء والمنتجات',
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'المنتج',
              value: productId?.toString(),
              hint: 'اختر منتجًا أو اكتب ملاحظة بند',
              options: [
                for (final p in products)
                  ('${xInt(p['ProductId'])}', xStr(p['ProductName'], 'منتج')),
              ],
              onChanged: (value) =>
                  setSheet(() => productId = int.tryParse(value ?? '')),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 1,
                  child: XTextField(
                    label: 'الكمية',
                    controller: itemQty,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: XTextField(
                    label: 'ملاحظة البند',
                    controller: itemNotes,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            XActionButton(
              label: 'إضافة بند',
              icon: Icons.add_rounded,
              color: AppColors.classicInfo(isDark),
              onTap: () {
                if (productId == null && itemNotes.text.trim().isEmpty) {
                  xSnack(context, 'اختر منتجًا أو اكتب ملاحظة البند',
                      error: true);
                  return;
                }
                final productName = products
                    .where((p) => xInt(p['ProductId']) == productId)
                    .map((p) => xStr(p['ProductName']))
                    .firstOrNull;
                setSheet(() {
                  items.add({
                    'productId': productId,
                    'quantity': double.tryParse(itemQty.text.trim()) ?? 1,
                    'notes': itemNotes.text.trim(),
                    '_name': productName ?? itemNotes.text.trim(),
                  });
                  productId = null;
                  itemNotes.clear();
                  itemQty.text = '1';
                });
              },
            ),
            for (var i = 0; i < items.length; i++) ...[
              const SizedBox(height: 8),
              xCard(
                context,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${xStr(items[i]['_name'], 'بند')} — '
                        'كمية ${xNum(items[i]['quantity'])}',
                        style: xStyle(
                          size: 13,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'حذف البند',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.classicError(isDark),
                      ),
                      onPressed: () => setSheet(() => items.removeAt(i)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            GoldButton(
              label: 'إنشاء الطلب',
              icon: Icons.assignment_turned_in_rounded,
              onPressed: saving
                  ? null
                  : () async {
                      if (partyId == null) {
                        xSnack(context, 'اختر العميل أولًا', error: true);
                        return;
                      }
                      setSheet(() => saving = true);
                      try {
                        final result = await _service.b2bCreateRequest({
                          'partyId': partyId,
                          'portalUserId': portalUserId,
                          'responsibleEmployeeId': responsibleId,
                          'requestType': requestType,
                          'requestedContactName': contactName.text.trim(),
                          'requestedContactPhone': contactPhone.text.trim(),
                          'notes': notes.text.trim(),
                          'items': [
                            for (final item in items)
                              {
                                'productId': item['productId'],
                                'quantity': item['quantity'],
                                'notes': item['notes'],
                              },
                          ],
                        });
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        xSnack(
                          context,
                          xStr(result['message'],
                              'تم إنشاء الطلب نيابة عن العميل'),
                        );
                        _load();
                      } catch (e) {
                        if (context.mounted) {
                          xSnack(context, e.toString(), error: true);
                        }
                        setSheet(() => saving = false);
                      }
                    },
            ),
          ],
        );
      },
    );
  }

  // ── حساب بوابة: إنشاء/تعديل ───────────────────────────────
  Future<void> _portalUserSheet({Map<String, dynamic>? existing}) async {
    final partySearch = TextEditingController();
    final fullName =
        TextEditingController(text: xStr(existing?['FullName']));
    final userName =
        TextEditingController(text: xStr(existing?['UserName']));
    final password = TextEditingController();
    final email = TextEditingController(text: xStr(existing?['Email']));
    final mobile = TextEditingController(text: xStr(existing?['Mobile']));

    var parties = <Map<String, dynamic>>[];
    var employees = <Map<String, dynamic>>[];
    int? partyId =
        existing == null ? null : xInt(existing['PartyId']);
    int? responsibleId = existing == null ||
            xInt(existing['ResponsibleEmployeeId']) == 0
        ? null
        : xInt(existing['ResponsibleEmployeeId']);
    var isActive = existing == null || xBool(existing['IsActive']);
    var canViewPrices =
        existing == null || xBool(existing['CanViewPrices']);
    var canViewFinancials =
        existing == null || xBool(existing['CanViewFinancials']);
    var canRequestQuotation =
        existing == null || xBool(existing['CanRequestQuotation']);
    var canUploadPaymentProof =
        existing == null || xBool(existing['CanUploadPaymentProof']);
    var loaded = false;
    var saving = false;

    Future<void> loadLookups(StateSetter setSheet) async {
      try {
        final data =
            await _service.b2bLookups(search: partySearch.text.trim());
        parties = xList(data['parties']);
        employees = xList(data['employees']);
        // إبقاء عميل الحساب الحالي ظاهرًا حتى لو لم يطابق البحث.
        if (existing != null &&
            !parties.any((p) => xInt(p['Id']) == partyId)) {
          parties = [
            {
              'Id': partyId,
              'Name': xStr(existing['PartyName'], 'العميل الحالي'),
            },
            ...parties,
          ];
        }
      } catch (_) {}
      setSheet(() {});
    }

    await xSheet<void>(
      context,
      title: existing == null ? 'حساب بوابة جديد' : 'تعديل حساب البوابة',
      body: (setSheet) {
        if (!loaded) {
          loaded = true;
          loadLookups(setSheet);
        }
        final isDark = _isDark;
        Widget toggle(String label, bool value, ValueChanged<bool> onChanged) {
          return SwitchListTile(
            value: value,
            onChanged: (v) => setSheet(() => onChanged(v)),
            contentPadding: EdgeInsets.zero,
            activeThumbColor: AppColors.gold,
            title: Text(
              label,
              style: xStyle(
                size: 13.5,
                weight: FontWeight.w700,
                color: AppColors.classicText(isDark),
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            XTextField(
              label: 'بحث العميل',
              controller: partySearch,
              hint: 'اكتب اسم العميل ثم اضغط بحث',
            ),
            const SizedBox(height: 8),
            XActionButton(
              label: 'بحث العملاء',
              icon: Icons.search_rounded,
              color: AppColors.classicGold(isDark),
              onTap: () => loadLookups(setSheet),
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'العميل',
              value: partyId?.toString(),
              hint: 'اختر العميل أولًا',
              options: [
                for (final p in parties)
                  ('${xInt(p['Id'])}', xStr(p['Name'], 'عميل')),
              ],
              onChanged: (value) =>
                  setSheet(() => partyId = int.tryParse(value ?? '')),
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'الاسم الكامل',
              controller: fullName,
              requiredMark: true,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'اسم المستخدم',
              controller: userName,
              requiredMark: true,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: existing == null
                  ? 'كلمة المرور'
                  : 'كلمة مرور جديدة (اتركها فارغة للإبقاء)',
              controller: password,
              obscureText: true,
              requiredMark: existing == null,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'البريد الإلكتروني',
              controller: email,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'الهاتف',
              controller: mobile,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'المسؤول (اختياري)',
              value: responsibleId?.toString(),
              hint: 'بدون مسؤول',
              options: [
                for (final e in employees)
                  ('${xInt(e['Id'])}', xStr(e['Name'], 'موظف')),
              ],
              onChanged: (value) =>
                  setSheet(() => responsibleId = int.tryParse(value ?? '')),
            ),
            const SizedBox(height: 8),
            toggle('الحساب نشط', isActive, (v) => isActive = v),
            toggle('يرى الأسعار', canViewPrices, (v) => canViewPrices = v),
            toggle('يرى البيانات المالية', canViewFinancials,
                (v) => canViewFinancials = v),
            toggle('يطلب عرض سعر', canRequestQuotation,
                (v) => canRequestQuotation = v),
            toggle('يرفع إثبات دفع', canUploadPaymentProof,
                (v) => canUploadPaymentProof = v),
            const SizedBox(height: 14),
            GoldButton(
              label: existing == null ? 'إنشاء الحساب' : 'حفظ الحساب',
              icon: Icons.save_rounded,
              onPressed: saving
                  ? null
                  : () async {
                      if (partyId == null) {
                        xSnack(context, 'اختر العميل أولًا', error: true);
                        return;
                      }
                      if (fullName.text.trim().isEmpty ||
                          userName.text.trim().isEmpty) {
                        xSnack(context, 'الاسم واسم المستخدم مطلوبان',
                            error: true);
                        return;
                      }
                      if (existing == null &&
                          password.text.trim().isEmpty) {
                        xSnack(context,
                            'كلمة المرور مطلوبة عند إنشاء الحساب',
                            error: true);
                        return;
                      }
                      setSheet(() => saving = true);
                      try {
                        final result = await _service.b2bSavePortalUser({
                          'portalUserId': existing == null
                              ? null
                              : xInt(existing['PortalUserId']),
                          'partyId': partyId,
                          'responsibleEmployeeId': responsibleId,
                          'fullName': fullName.text.trim(),
                          'userName': userName.text.trim(),
                          'password': password.text.trim(),
                          'email': email.text.trim(),
                          'mobile': mobile.text.trim(),
                          'isActive': isActive,
                          'canViewPrices': canViewPrices,
                          'canViewFinancials': canViewFinancials,
                          'canRequestQuotation': canRequestQuotation,
                          'canUploadPaymentProof': canUploadPaymentProof,
                        });
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        xSnack(context,
                            xStr(result['message'], 'تم حفظ الحساب'));
                        _load();
                      } catch (e) {
                        if (context.mounted) {
                          xSnack(context, e.toString(), error: true);
                        }
                        setSheet(() => saving = false);
                      }
                    },
            ),
          ],
        );
      },
    );
  }
}

/// تفاصيل طلب B2B وتحديث حالته بمرآة UpdateStatusAsync.
class _B2bRequestDetailScreen extends StatefulWidget {
  final int requestId;

  const _B2bRequestDetailScreen({required this.requestId});

  @override
  State<_B2bRequestDetailScreen> createState() =>
      _B2bRequestDetailScreenState();
}

class _B2bRequestDetailScreenState extends State<_B2bRequestDetailScreen> {
  final MiscService _service = MiscService.instance;
  bool _loading = true;
  String? _error;
  bool _busy = false;
  Map<String, dynamic> _request = {};

  static const Map<String, String> _typeText = {
    'Quotation': 'طلب عرض سعر',
    'Reorder': 'إعادة طلب',
    'PaymentProof': 'إثبات دفع',
    'Support': 'دعم / استفسار',
  };

  static const Map<String, String> _statusText = {
    'New': 'جديد',
    'UnderReview': 'قيد المراجعة',
    'Converted': 'تم التحويل',
    'Closed': 'مغلق',
    'Rejected': 'مرفوض',
  };

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.b2bRequest(widget.requestId);
      if (!mounted) return;
      setState(() {
        _request = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final r = _request;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: xAppBar(context, title: 'طلب B2B #${widget.requestId}'),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل الطلب…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else ...[
              xAnchor(
                icon: Icons.assignment_rounded,
                title: xStr(r['PartyName'], 'عميل B2B'),
                subtitle:
                    '${_typeText[xStr(r['RequestType'])] ?? xStr(r['RequestType'])}'
                    ' — ${_statusText[xStr(r['Status'])] ?? xStr(r['Status'])}',
              ),
              const SizedBox(height: 12),
              xCard(
                context,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    xSectionTitle(
                      context,
                      title: 'بيانات الطلب',
                      icon: Icons.info_rounded,
                    ),
                    const SizedBox(height: 8),
                    xInfoLine(
                      context,
                      icon: Icons.schedule_rounded,
                      label: 'تاريخ الإنشاء',
                      value: xDateTimeText(r['CreatedAt']),
                    ),
                    if (xStr(r['CreatedBy']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.person_rounded,
                        label: 'أُنشئ بواسطة',
                        value: xStr(r['CreatedBy']),
                      ),
                    if (xStr(r['PortalUserName']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.people_rounded,
                        label: 'مستخدم البوابة',
                        value: xStr(r['PortalUserName']),
                      ),
                    if (xStr(r['ResponsibleEmployeeName']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.badge_rounded,
                        label: 'المسؤول',
                        value: xStr(r['ResponsibleEmployeeName']),
                      ),
                    if (xStr(r['RequestedContactName']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.contact_page_rounded,
                        label: 'جهة الاتصال',
                        value:
                            '${xStr(r['RequestedContactName'])} ${xStr(r['RequestedContactPhone'])}',
                      ),
                    if (xStr(r['Notes']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.notes_rounded,
                        label: 'ملاحظات العميل',
                        value: xStr(r['Notes']),
                      ),
                    if (xStr(r['InternalNotes']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.lock_rounded,
                        label: 'ملاحظات داخلية',
                        value: xStr(r['InternalNotes']),
                      ),
                    if (xStr(r['CustomerResponse']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.reply_rounded,
                        label: 'رد العميل',
                        value: xStr(r['CustomerResponse']),
                      ),
                    if (xInt(r['RelatedQuotationId']) > 0)
                      xInfoLine(
                        context,
                        icon: Icons.request_quote_rounded,
                        label: 'عرض السعر المرتبط',
                        value: '#${xInt(r['RelatedQuotationId'])}',
                      ),
                    if (xInt(r['RelatedInvoiceId']) > 0)
                      xInfoLine(
                        context,
                        icon: Icons.receipt_rounded,
                        label: 'الفاتورة المرتبطة',
                        value: '#${xInt(r['RelatedInvoiceId'])}',
                      ),
                    if (xStr(r['HandledBy']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.task_alt_rounded,
                        label: 'آخر معالجة',
                        value:
                            '${xStr(r['HandledBy'])} — ${xDateTimeText(r['HandledAt'])}',
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              xCard(
                context,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    xSectionTitle(
                      context,
                      title: 'بنود الطلب',
                      icon: Icons.inventory_2_rounded,
                    ),
                    const SizedBox(height: 8),
                    if (xList(r['Items']).isEmpty)
                      Text(
                        'لا توجد بنود مسجلة على هذا الطلب.',
                        style: xStyle(
                          size: 13,
                          color: AppColors.classicText2(isDark),
                        ),
                      )
                    else
                      for (final item in xList(r['Items']))
                        xInfoLine(
                          context,
                          icon: Icons.shopping_bag_rounded,
                          label: xStr(item['ProductName'], 'بند'),
                          value:
                              'كمية ${xNum(item['Quantity'])}'
                              '${xStr(item['Notes']).isEmpty ? '' : ' — ${xStr(item['Notes'])}'}',
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              xCard(
                context,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    xSectionTitle(
                      context,
                      title: 'المرفقات',
                      icon: Icons.attach_file_rounded,
                    ),
                    const SizedBox(height: 8),
                    if (xList(r['Attachments']).isEmpty)
                      Text(
                        'لا توجد مرفقات على هذا الطلب.',
                        style: xStyle(
                          size: 13,
                          color: AppColors.classicText2(isDark),
                        ),
                      )
                    else
                      for (final att in xList(r['Attachments']))
                        xInfoLine(
                          context,
                          icon: Icons.description_rounded,
                          label: xStr(att['FileName'], 'ملف'),
                          value:
                              '${xDateTimeText(att['UploadedAt'])}'
                              '${xStr(att['UploadedBy']).isEmpty ? '' : ' — ${xStr(att['UploadedBy'])}'}',
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              GoldButton(
                label: 'تحديث حالة الطلب',
                icon: Icons.swap_horiz_rounded,
                onPressed: _busy ? null : _statusSheet,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _statusSheet() async {
    final internalNotes =
        TextEditingController(text: xStr(_request['InternalNotes']));
    final customerResponse =
        TextEditingController(text: xStr(_request['CustomerResponse']));
    final quotationId = TextEditingController(
      text: xInt(_request['RelatedQuotationId']) > 0
          ? '${xInt(_request['RelatedQuotationId'])}'
          : '',
    );
    final invoiceId = TextEditingController(
      text: xInt(_request['RelatedInvoiceId']) > 0
          ? '${xInt(_request['RelatedInvoiceId'])}'
          : '',
    );
    var status = xStr(_request['Status'], 'New');
    var saving = false;

    await xSheet<void>(
      context,
      title: 'تحديث حالة الطلب',
      body: (setSheet) {
        final isDark = _isDark;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            XDropdown(
              label: 'الحالة',
              value: status,
              options: [
                for (final entry in _statusText.entries)
                  (entry.key, entry.value),
              ],
              onChanged: (value) =>
                  setSheet(() => status = value ?? 'New'),
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'ملاحظات داخلية',
              controller: internalNotes,
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'رد يظهر للعميل',
              controller: customerResponse,
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: XTextField(
                    label: 'رقم عرض السعر (اختياري)',
                    controller: quotationId,
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: XTextField(
                    label: 'رقم الفاتورة (اختياري)',
                    controller: invoiceId,
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'يتحقق الخادم أن العرض والفاتورة لنفس عميل الطلب، '
              'ويشتق أحدهما من الآخر عند الحاجة كما في الويب.',
              style: xStyle(
                size: 12,
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 14),
            GoldButton(
              label: 'حفظ الحالة',
              icon: Icons.save_rounded,
              onPressed: saving
                  ? null
                  : () async {
                      setSheet(() => saving = true);
                      setState(() => _busy = true);
                      try {
                        final result = await _service.b2bUpdateStatus(
                          widget.requestId,
                          {
                            'status': status,
                            'internalNotes': internalNotes.text.trim(),
                            'customerResponse': customerResponse.text.trim(),
                            'quotationId':
                                int.tryParse(quotationId.text.trim()),
                            'invoiceId':
                                int.tryParse(invoiceId.text.trim()),
                          },
                        );
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        xSnack(context,
                            xStr(result['message'], 'تم تحديث حالة الطلب'));
                        await _load();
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
}
