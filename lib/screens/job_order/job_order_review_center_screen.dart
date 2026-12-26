import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_order_module_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'execution_order_detail_screen.dart';
import 'job_order_gallery_screen.dart';
import 'job_order_review_screen.dart';
import 'job_order_sheet_screen.dart';

/// مركز مراجعة أوامر التشغيل (بند بيومى 6) — شاشة أصلية
/// بأربع تبويبات هي مراحل مراجعة الجوب أوردر الحقيقية
/// وإغلاقها كما في شاشة المراجعة الحالية: مراجعة مهندس
/// التنفيذ، إغلاق المديرين، متابعة العميل، معتمد ومنتهى.
/// كل أمر بمنتجاته ومكوناته وعدد صوره الناقصة واضحًا على
/// الأمر وعلى كل منتج ومكوّن (نموذج معرض بند 5: صورة 3D
/// معتمدة لكل منتج، ورسم 2D وتصميم تصنيع معتمدان لكل مكوّن،
/// والنهائية اختيارية)، ومنتج واحد مفتوح في كل مرة.
/// أزرار الإجراءات هي إجراءات المراجعة الحالية نفسها بأعلام
/// الخادم، وتنفيذها على مسارات المراجعة الحالية ببواباتها
/// الخادمية. لا WebView ولا أسعار ولا تكاليف.
class JobOrderReviewCenterScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const JobOrderReviewCenterScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<JobOrderReviewCenterScreen> createState() =>
      _JobOrderReviewCenterScreenState();
}

class _JobOrderReviewCenterScreenState
    extends State<JobOrderReviewCenterScreen> {
  final JobOrderModuleService _service = JobOrderModuleService();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();

  Map<String, dynamic> _data = {};
  bool _loading = true;
  String? _error;
  String _tab = 'Reviewing';
  String _filter = 'all';
  String _query = '';
  int? _expandedInvoiceId;
  String? _expandedProductKey;
  int? _busyInvoiceId;
  bool _affectsCost = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;
  List<Map<String, dynamic>> get _tabs => mList(_data['tabs']);
  List<Map<String, dynamic>> get _rows => mList(_data['rows']);
  Map<String, dynamic> get _totals => mMap(_data['totals']);

  static const _tabIcons = <String, IconData>{
    'Reviewing': Icons.engineering_rounded,
    'WaitingManagers': Icons.groups_rounded,
    'FollowUp': Icons.support_agent_rounded,
    'Closed': Icons.verified_rounded,
  };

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
    _searchController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getReviewCenter();
      if (!mounted) return;
      setState(() {
        _data = data;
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

  List<Map<String, dynamic>> get _tabRows =>
      _rows.where((row) => mStr(row['tab']) == _tab).toList();

  List<Map<String, dynamic>> get _visibleRows {
    final query = _query.trim().toLowerCase();
    return _tabRows.where((row) {
      if (_filter == 'action' && !mBool(row['hasAction'])) return false;
      if (_filter == 'missing' && mInt(row['missingCount']) <= 0) {
        return false;
      }
      if (query.isEmpty) return true;
      final people = mMap(row['people']);
      final haystack = [
        mStr(row['partyName']),
        mStr(row['invoiceNumber']),
        mStr(row['partyPhone']),
        mStr(people['designName']),
        mStr(people['executionName']),
        mStr(people['salesName']),
        for (final product in mList(row['products'])) mStr(product['name']),
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  String get _tabLabel {
    for (final tab in _tabs) {
      if (mStr(tab['key']) == _tab) return mStr(tab['label']);
    }
    return '';
  }

  Color _tabColor(bool isDark, String key) {
    switch (key) {
      case 'WaitingManagers':
        return AppColors.classicWarning(isDark);
      case 'FollowUp':
        return AppColors.classicInfo(isDark);
      case 'Closed':
        return AppColors.classicSuccess(isDark);
      default:
        return AppColors.classicGold(isDark);
    }
  }

  Future<void> _openScreen(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted && !_isDebug) _load();
  }

  Future<void> _addEntry(
    Map<String, dynamic> row,
    String kind, {
    String? target,
    String? seat,
    bool bodyRequired = true,
  }) async {
    final invoiceId = mInt(row['invoiceId']);
    if (invoiceId <= 0 || _busyInvoiceId != null || _isDebug) return;
    final body = _bodyController.text.trim();
    if (bodyRequired && body.isEmpty) {
      mSnack(context, 'اكتب النص.', error: true);
      return;
    }
    setState(() => _busyInvoiceId = invoiceId);
    try {
      final res = await _service.addReviewEntry(
        invoiceId,
        kind: kind,
        body: body.isEmpty ? null : body,
        target: target,
        seat: seat,
        affectsCost: _affectsCost,
      );
      if (!mounted) return;
      mSnack(context, mStr(res['message'], 'تم التسجيل.'));
      _bodyController.clear();
      setState(() => _affectsCost = false);
      await _load();
      _followInvoice(invoiceId);
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyInvoiceId = null);
    }
  }

  Future<void> _reopen(Map<String, dynamic> row) async {
    final invoiceId = mInt(row['invoiceId']);
    if (invoiceId <= 0 || _busyInvoiceId != null || _isDebug) return;
    setState(() => _busyInvoiceId = invoiceId);
    try {
      final res = await _service.reopenReview(invoiceId);
      if (!mounted) return;
      mSnack(context, mStr(res['message'], 'عادت المراجعة إلى مهندس التنفيذ.'));
      await _load();
      _followInvoice(invoiceId);
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyInvoiceId = null);
    }
  }

  /// بعد إجراء قد ينتقل الأمر لتبويب آخر؛ ننتقل معه حتى لا
  /// يختفي من أمام المستخدم.
  void _followInvoice(int invoiceId) {
    for (final row in _rows) {
      if (mInt(row['invoiceId']) == invoiceId) {
        setState(() => _tab = mStr(row['tab'], _tab));
        return;
      }
    }
  }

  Widget _missingBadge(bool isDark, int missing, int required) {
    // تصغير الشارة عند خط الإعدادات الكبير بدل فيض البطاقة.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: missing <= 0
          ? StatusBadge(
              label: 'الصور المطلوبة مكتملة',
              color: AppColors.classicSuccess(isDark),
              icon: Icons.check_circle_rounded,
              small: true,
            )
          : StatusBadge(
              label: 'صور ناقصة: $missing من $required',
              color: AppColors.classicError(isDark),
              icon: Icons.image_not_supported_rounded,
              small: true,
            ),
    );
  }

  Widget _tabsRow(bool isDark) {
    final tabs = _tabs.isEmpty
        ? const [
            {'key': 'Reviewing', 'label': 'مراجعة مهندس التنفيذ', 'count': 0},
            {'key': 'WaitingManagers', 'label': 'إغلاق المديرين', 'count': 0},
            {'key': 'FollowUp', 'label': 'متابعة العميل', 'count': 0},
            {'key': 'Closed', 'label': 'معتمد ومنتهى', 'count': 0},
          ]
        : _tabs;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final tab in tabs) ...[
            MStatTile(
              label: mStr(tab['label']),
              count: mInt(tab['count']),
              icon: _tabIcons[mStr(tab['key'])] ?? Icons.rate_review_rounded,
              color: _tabColor(isDark, mStr(tab['key'])),
              selected: _tab == mStr(tab['key']),
              onTap: () => setState(() {
                _tab = mStr(tab['key']);
                _expandedInvoiceId = null;
                _expandedProductKey = null;
              }),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _filtersRow(bool isDark) {
    final tabRows = _tabRows;
    final actionCount = tabRows.where((r) => mBool(r['hasAction'])).length;
    final missingCount = tabRows
        .where((r) => mInt(r['missingCount']) > 0)
        .length;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          MChip(
            label: 'الكل في التبويب (${tabRows.length})',
            active: _filter == 'all',
            icon: Icons.list_alt_rounded,
            onTap: () => setState(() => _filter = 'all'),
          ),
          const SizedBox(width: 8),
          MChip(
            label: 'مطلوب مني إجراء ($actionCount)',
            active: _filter == 'action',
            icon: Icons.task_alt_rounded,
            onTap: () => setState(() => _filter = 'action'),
          ),
          const SizedBox(width: 8),
          MChip(
            label: 'صور ناقصة ($missingCount)',
            active: _filter == 'missing',
            icon: Icons.image_not_supported_rounded,
            onTap: () => setState(() => _filter = 'missing'),
          ),
        ],
      ),
    );
  }

  Widget _productCard(
    bool isDark,
    Map<String, dynamic> row,
    Map<String, dynamic> product,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final invoiceId = mInt(row['invoiceId']);
    final key = '$invoiceId:${mInt(product['productId'])}';
    final expanded = _expandedProductKey == key;
    final missing = mInt(product['missingCount']);
    final required = mInt(product['requiredCount']);
    final approvedUrl = JobOrderModuleService.approvedThreeDUrl(
      product['approvedThreeD'],
    );
    final missingLabels = ((product['missingLabels'] as List?) ?? const [])
        .map((label) => label.toString())
        .toList();
    return Container(
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: expanded
              ? AppColors.classicGold(isDark).withValues(alpha: 0.6)
              : AppColors.classicBorder(isDark),
          width: expanded ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => setState(() {
              // منتج واحد مفتوح في كل مرة.
              _expandedProductKey = expanded ? null : key;
            }),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: Container(
                      width: 52,
                      height: 52,
                      color: AppColors.classicCard(isDark),
                      child: approvedUrl.isEmpty
                          ? Icon(
                              Icons.chair_rounded,
                              color: AppColors.classicGold(isDark),
                              size: 26,
                            )
                          : Image.network(
                              approvedUrl,
                              fit: BoxFit.cover,
                              headers: JobOrderModuleService.imageHeaders,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.chair_rounded,
                                color: AppColors.classicGold(isDark),
                                size: 26,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${mStr(product['name'], 'منتج')} × ${mQty(product['quantity'])}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            color: AppColors.classicText(isDark),
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        if (mStr(product['alternativeName']).isNotEmpty)
                          Text(
                            'البديل: ${mStr(product['alternativeName'])}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.classicText2(isDark),
                              fontSize: 12,
                            ),
                          ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _missingBadge(isDark, missing, required),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: StatusBadge(
                                label:
                                    '${mList(product['components']).length} مكوّن',
                                color: AppColors.classicText2(isDark),
                                icon: Icons.extension_rounded,
                                small: true,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.classicGold(isDark),
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Divider(color: AppColors.classicBorder(isDark), height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  mInfoLine(
                    context,
                    isDark,
                    'صورة 3D للمنتج',
                    approvedUrl.isEmpty
                        ? 'ناقصة — لا توجد صورة 3D معتمدة بعد'
                        : 'معتمدة على هذا الجوب أوردر',
                    strong: true,
                  ),
                  if (missingLabels.isNotEmpty)
                    mInfoLine(
                      context,
                      isDark,
                      'ناقص المنتج نفسه',
                      missingLabels.join('، '),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'المكوّنات وصورها المطلوبة',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (mList(product['components']).isEmpty)
                    Text(
                      'لا مكوّنات مسجلة لهذا المنتج.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 12.5,
                      ),
                    )
                  else
                    for (final component in mList(product['components']))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.extension_rounded,
                              size: 17,
                              color: AppColors.classicGold(isDark),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${mStr(component['name'], 'مكوّن')} × ${mQty(component['quantity'])}',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: AppColors.classicText(isDark),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  _missingBadge(
                                    isDark,
                                    mInt(component['missingCount']),
                                    mInt(component['requiredCount']),
                                  ),
                                  if (((component['missingLabels'] as List?) ??
                                          const [])
                                      .isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'الناقص: ${((component['missingLabels'] as List?) ?? const []).join('، ')}',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: AppColors.classicError(isDark),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                          height: 1.5,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 4),
                  MActionButton(
                    label: missing > 0
                        ? 'معرض الصور — إضافة واعتماد الناقص ($missing)'
                        : 'معرض صور الجوب أوردر',
                    icon: Icons.photo_library_rounded,
                    color: AppColors.classicGold(isDark),
                    onTap: () => _openScreen(
                      JobOrderGalleryScreen(
                        invoiceId: invoiceId,
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _actionsCard(bool isDark, Map<String, dynamic> row) {
    final actions = mMap(row['actions']);
    final busy = _busyInvoiceId == mInt(row['invoiceId']);
    final canClose =
        mBool(actions['canCloseFactory']) ||
        mBool(actions['canCloseProduction']);
    final hasAny = actions.values.any((v) => v == true);
    if (mBool(row['closed'])) {
      return AppCard(
        child: Row(
          children: [
            Icon(
              Icons.verified_rounded,
              color: AppColors.classicSuccess(isDark),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'معتمد ومنتهى — المراجعة مغلقة.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicSuccess(isDark),
                  fontWeight: FontWeight.w900,
                  height: 1.6,
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (!hasAny) {
      return AppCard(
        child: Text(
          'لا إجراء مطلوبًا منك في هذه المرحلة. ${mStr(row['phaseText'])}.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: AppColors.classicText2(isDark), height: 1.6),
        ),
      );
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'المطلوب الآن',
            subtitle: mStr(row['phaseText']),
            icon: Icons.rate_review_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 10),
          MTextField(
            label: 'النص',
            controller: _bodyController,
            hint: 'اكتب الاستفسار أو الملاحظة أو طلب التعديل…',
            maxLines: 3,
          ),
          if (canClose) ...[
            const SizedBox(height: 6),
            CheckboxListTile(
              value: _affectsCost,
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'طلب التعديل له أثر على التكلفة',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              subtitle: const Text(
                'يصل تنبيه بلا مبلغ للمصنع ومديره ومهندس التنفيذ',
              ),
              onChanged: (value) =>
                  setState(() => _affectsCost = value ?? false),
            ),
          ],
          const SizedBox(height: 10),
          if (mBool(actions['canFinish']))
            MActionButton(
              label: 'إنهاء المراجعة',
              icon: Icons.task_alt_rounded,
              color: AppColors.classicGold(isDark),
              busy: busy,
              onTap: () => _addEntry(row, 'Finish', bodyRequired: false),
            ),
          if (mBool(actions['canInquire'])) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: MActionButton(
                    label: 'استفسار للتصميم',
                    icon: Icons.design_services_rounded,
                    color: AppColors.classicInfo(isDark),
                    busy: busy,
                    onTap: () => _addEntry(row, 'Inquiry', target: 'Design'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'استفسار للمبيعات',
                    icon: Icons.storefront_rounded,
                    color: AppColors.classicInfo(isDark),
                    busy: busy,
                    onTap: () => _addEntry(row, 'Inquiry', target: 'Sales'),
                  ),
                ),
              ],
            ),
          ],
          if (mBool(actions['canCloseFactory'])) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: MActionButton(
                    label: 'اعتماد مبدئي (المصنع)',
                    icon: Icons.factory_rounded,
                    color: AppColors.classicSuccess(isDark),
                    busy: busy,
                    onTap: () => _addEntry(
                      row,
                      'Preliminary',
                      seat: 'Factory',
                      bodyRequired: false,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'طلب تعديل (المصنع)',
                    icon: Icons.edit_note_rounded,
                    color: AppColors.classicWarning(isDark),
                    busy: busy,
                    onTap: () => _addEntry(row, 'Change', seat: 'Factory'),
                  ),
                ),
              ],
            ),
          ],
          if (mBool(actions['canCloseProduction'])) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: MActionButton(
                    label: 'اعتماد مبدئي (الإنتاج)',
                    icon: Icons.precision_manufacturing_rounded,
                    color: AppColors.classicSuccess(isDark),
                    busy: busy,
                    onTap: () => _addEntry(
                      row,
                      'Preliminary',
                      seat: 'Production',
                      bodyRequired: false,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'طلب تعديل (الإنتاج)',
                    icon: Icons.edit_note_rounded,
                    color: AppColors.classicWarning(isDark),
                    busy: busy,
                    onTap: () => _addEntry(row, 'Change', seat: 'Production'),
                  ),
                ),
              ],
            ),
          ],
          if (mBool(actions['canClientApprove'])) ...[
            MActionButton(
              label: 'وافق العميل',
              icon: Icons.verified_rounded,
              color: AppColors.classicSuccess(isDark),
              busy: busy,
              onTap: () =>
                  _addEntry(row, 'ClientApproved', bodyRequired: false),
            ),
            const SizedBox(height: 8),
            MActionButton(
              label: 'طلب العميل تعديلًا',
              icon: Icons.replay_rounded,
              color: AppColors.classicWarning(isDark),
              busy: busy,
              onTap: () => _addEntry(row, 'ClientChange'),
            ),
          ],
          if (mBool(actions['canNote']) || mBool(actions['canComment'])) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (mBool(actions['canNote']))
                  Expanded(
                    child: MActionButton(
                      label: 'إضافة ملاحظة',
                      icon: Icons.sticky_note_2_rounded,
                      color: AppColors.classicGold(isDark),
                      busy: busy,
                      onTap: () => _addEntry(row, 'Note'),
                    ),
                  ),
                if (mBool(actions['canNote']) && mBool(actions['canComment']))
                  const SizedBox(width: 8),
                if (mBool(actions['canComment']))
                  Expanded(
                    child: MActionButton(
                      label: 'إضافة تعليق',
                      icon: Icons.comment_rounded,
                      color: AppColors.classicInfo(isDark),
                      busy: busy,
                      onTap: () => _addEntry(row, 'Comment'),
                    ),
                  ),
              ],
            ),
          ],
          if (mBool(actions['canReopen'])) ...[
            const SizedBox(height: 8),
            MActionButton(
              label: 'إعادة الفتح لمهندس التنفيذ',
              icon: Icons.replay_circle_filled_rounded,
              color: AppColors.classicWarning(isDark),
              busy: busy,
              onTap: () => _reopen(row),
            ),
          ],
        ],
      ),
    );
  }

  Widget _orderCard(bool isDark, Map<String, dynamic> row) {
    final textTheme = Theme.of(context).textTheme;
    final invoiceId = mInt(row['invoiceId']);
    final expanded = _expandedInvoiceId == invoiceId;
    final people = mMap(row['people']);
    final missing = mInt(row['missingCount']);
    final required = mInt(row['requiredCount']);
    final lastEntry = row['lastEntry'] is Map ? mMap(row['lastEntry']) : null;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mStr(row['partyName'], 'العميل'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'فاتورة ${mStr(row['invoiceNumber'])} · '
                      '${mInt(row['productCount'])} منتج · '
                      '${mInt(row['componentCount'])} مكوّن · '
                      'الجولة ${mInt(row['roundNo'])}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicGold(isDark),
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: mStatusBadge(isDark, row['phaseText']),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _missingBadge(isDark, missing, required),
              if (mBool(row['hasAction']))
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatusBadge(
                    label: 'مطلوب منك إجراء',
                    color: AppColors.classicWarning(isDark),
                    icon: Icons.task_alt_rounded,
                    small: true,
                  ),
                ),
              if (mStr(row['orderStatus']).isNotEmpty)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatusBadge(
                    label: 'أمر التنفيذ: ${mStatusLabel(row['orderStatus'])}',
                    color: AppColors.classicInfo(isDark),
                    icon: Icons.assignment_turned_in_rounded,
                    small: true,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: AppColors.classicBorder(isDark), height: 1),
          const SizedBox(height: 8),
          mInfoLine(
            context,
            isDark,
            'مهندس التصميم',
            mStr(people['designName'], 'لم يُستلم'),
          ),
          mInfoLine(
            context,
            isDark,
            'مهندس التنفيذ',
            mStr(people['executionName'], 'لم يُستلم'),
          ),
          mInfoLine(
            context,
            isDark,
            'موظف المبيعات',
            mStr(people['salesName'], 'غير مسجّل'),
          ),
          if (mStr(row['partyPhone']).isNotEmpty)
            mInfoLine(
              context,
              isDark,
              'هاتف العميل',
              '\u2066${mStr(row['partyPhone'])}\u2069',
            ),
          if (mStr(row['branchName']).isNotEmpty)
            mInfoLine(context, isDark, 'الفرع', mStr(row['branchName'])),
          mInfoLine(
            context,
            isDark,
            'تاريخ الفاتورة',
            mDate(row['invoiceDate']),
          ),
          mInfoLine(
            context,
            isDark,
            'تاريخ التسليم',
            mStr(row['deliveryDate']).isEmpty
                ? 'غير مسجّل'
                : mDate(row['deliveryDate']),
            strong: true,
          ),
          if (mStr(row['approvedAt']).isNotEmpty)
            mInfoLine(
              context,
              isDark,
              'تاريخ الاعتماد',
              mDate(row['approvedAt']),
            ),
          mInfoLine(
            context,
            isDark,
            'مدير المصنع',
            mStr(row['factoryCloseText'], 'لم يُغلق'),
          ),
          mInfoLine(
            context,
            isDark,
            'مدير الإنتاج',
            mStr(row['productionCloseText'], 'لم يُغلق'),
          ),
          if (missing > 0 && mStr(row['missingText']).isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'الناقص: ${mStr(row['missingText'])}',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicError(isDark),
                fontWeight: FontWeight.w700,
                fontSize: 12,
                height: 1.6,
              ),
            ),
          ],
          const SizedBox(height: 10),
          MActionButton(
            label: expanded ? 'إغلاق الأمر' : 'فتح الأمر والمنتجات والإجراءات',
            icon: expanded
                ? Icons.expand_less_rounded
                : Icons.expand_more_rounded,
            color: AppColors.classicGold(isDark),
            onTap: () => setState(() {
              _expandedInvoiceId = expanded ? null : invoiceId;
              _expandedProductKey = null;
              _bodyController.clear();
              _affectsCost = false;
            }),
          ),
          if (expanded) ...[
            const SizedBox(height: 14),
            AppSectionHeader(
              title: 'المنتجات وصورها',
              subtitle:
                  'منتج واحد مفتوح في كل مرة، وعدد الناقص على كل منتج ومكوّن',
              icon: Icons.inventory_2_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: 10),
            if (mList(row['products']).isEmpty)
              const AppEmpty(
                message: 'لا منتجات على هذه الفاتورة',
                icon: Icons.inventory_2_rounded,
              )
            else
              for (final product in mList(row['products'])) ...[
                _productCard(isDark, row, product),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 6),
            _actionsCard(isDark, row),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: MActionButton(
                    label: missing > 0
                        ? 'معرض الصور (ناقص $missing)'
                        : 'معرض الصور',
                    icon: Icons.photo_library_rounded,
                    color: AppColors.classicGold(isDark),
                    onTap: () => _openScreen(
                      JobOrderGalleryScreen(
                        invoiceId: invoiceId,
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'مراجعة الجوب أوردر',
                    icon: Icons.rate_review_rounded,
                    color: AppColors.classicInfo(isDark),
                    onTap: () => _openScreen(
                      JobOrderReviewScreen(
                        invoiceId: invoiceId,
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: MActionButton(
                    label: 'ورقة الجوب أوردر',
                    icon: Icons.description_rounded,
                    color: AppColors.classicGold(isDark),
                    onTap: () => _openScreen(
                      JobOrderSheetScreen(
                        invoiceId: invoiceId,
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'أمر التنفيذ',
                    icon: Icons.assignment_turned_in_rounded,
                    color: AppColors.classicInfo(isDark),
                    onTap: () => _openScreen(
                      ExecutionOrderDetailScreen(
                        invoiceId: invoiceId,
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (lastEntry != null) ...[
              const SizedBox(height: 12),
              AppSectionHeader(
                title: 'آخر حركة مراجعة',
                subtitle:
                    '${mStr(lastEntry['kindText'])} · الجولة ${mInt(lastEntry['roundNo'])} · ${mDateTimeText(lastEntry['createdAt'])}',
                icon: Icons.history_rounded,
                accent: AppColors.classicGold(isDark),
              ),
              const SizedBox(height: 8),
              Text(
                mStr(lastEntry['body']),
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText(isDark),
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'بواسطة ${mStr(lastEntry['createdBy'], 'غير مسجّل')}'
                '${mBool(lastEntry['affectsCost']) ? ' · له أثر على التكلفة' : ''}',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final visible = _visibleRows;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      drawer: AppDrawer(
        userId: widget.userId,
        username: widget.username,
        currentRoute: 'frm_JobOrders/review-center',
      ),
      appBar: mAppBar(
        context,
        title: 'مركز مراجعة أوامر التشغيل',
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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            mAnchor(
              context,
              icon: Icons.rate_review_rounded,
              title: 'مركز مراجعة أوامر التشغيل',
              subtitle: _loading
                  ? 'مراحل المراجعة الأربع، وعدد الصور الناقصة على كل أمر ومنتج ومكوّن'
                  : '${mInt(_totals['orders'])} أمر تشغيل · '
                        'صور ناقصة ${mInt(_totals['missingCount'])} من '
                        '${mInt(_totals['requiredCount'])} مطلوبة · '
                        'مطلوب منك إجراء في ${mInt(_totals['actionCount'])}',
            ),
            const SizedBox(height: 12),
            MSearchBar(
              controller: _searchController,
              hint: 'ابحث بالعميل أو الفاتورة أو الهاتف أو المنتج…',
              onSearch: () => setState(() => _query = _searchController.text),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 12),
            _tabsRow(isDark),
            const SizedBox(height: 10),
            _filtersRow(isDark),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 56),
                child: AppLoading(
                  message: 'جارٍ تحميل مركز مراجعة أوامر التشغيل…',
                ),
              )
            else if (_error != null)
              AppError(message: _error!, onRetry: _load)
            else ...[
              if (_data['ready'] == false) ...[
                AppCard(
                  child: Text(
                    mStr(_data['message'], 'مراجعة الجوب أوردر غير مهيأة بعد.'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicWarning(isDark),
                      fontWeight: FontWeight.w800,
                      height: 1.6,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (mBool(_data['capped'])) ...[
                AppCard(
                  child: Text(
                    'يُعرض أحدث 1000 أمر تشغيل؛ ابحث بالعميل أو الفاتورة للوصول لأمر أقدم.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicWarning(isDark),
                      fontWeight: FontWeight.w700,
                      height: 1.6,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (visible.isEmpty)
                AppEmpty(
                  message: 'لا أوامر في «$_tabLabel» بهذا الترشيح',
                  hint: 'غيّر التبويب أو الترشيح أو امسح البحث',
                  icon: _tabIcons[_tab] ?? Icons.rate_review_rounded,
                  onRefresh: _load,
                )
              else
                for (final row in visible) ...[
                  _orderCard(isDark, row),
                  const SizedBox(height: 12),
                ],
            ],
          ],
        ),
      ),
    );
  }
}
