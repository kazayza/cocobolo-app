import 'package:flutter/material.dart';

import 'dart:ui' as ui;

import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../widgets/design_kit.dart';
import '../services/theme_service.dart';
import '../services/recovery_service.dart';
import '../services/permission_service.dart';
import 'opportunity_details_screen.dart';
import 'client_card_screen.dart';
import 'lost_recovery_report_screen.dart';

import '../widgets/app_drawer.dart';

/// استرداد الفرص الخاسرة — نفس الحقول والأزرار والمسارات والصلاحيات
/// الحالية، بلغة شاشة «طلب إذن» المرجع المعتمد من أحمد 2026-12-28:
/// شريط نافي بأيقونة ذهبية في مربع شفاف وعنوان/وصف وكبسولة ذهبية،
/// هيرو متدرج نافي بقيمة ذهبية كبيرة وصندوق زجاجي وحبوب زجاجية،
/// كروت بيضاء بأقسام وشبكة بيانات معنونة بكل الحقول، بلاطات مختارها
/// نافي بحد ذهبي وعلامة ذهبية، مدخلات slate بأيقونة ذهبية داكنة
/// وتركيز ذهبي، وشريط سفلي أبيض بزر ذهبي في نوافذ الإجراءات.
/// خط إعدادات أحمد بلا فرض عائلة، ونص لا يقل عن 11، وتواريخ عربية،
/// وهاتف معزول الاتجاه مع أيقونته وواتساب بأيقونته الأصلية.
class LostRecoveryScreen extends StatefulWidget {
  final int userId;
  final String username;

  const LostRecoveryScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<LostRecoveryScreen> createState() => _LostRecoveryScreenState();
}

class _LostRecoveryScreenState extends State<LostRecoveryScreen> {
  bool _loading = true;
  bool _busy = false;
  bool _exporting = false;
  bool _searching = false;
  bool _loadingMore = false;

  Map<String, dynamic> _stats = {
    'LostCount': 0,
    'LostValue': 0,
    'UnassignedCount': 0,
    'RevivedThisMonth': 0,
    'UncontactedCount': 0,
  };
  List<dynamic> _items = [];
  int _total = 0;
  int _page = 1;
  bool _hasMore = false;
  int _lateCount = 0;
  int _pendingNew = 0;
  int _myEmpId = 0;

  List<dynamic> _stages = [];
  List<dynamic> _history = [];

  final _searchCtrl = TextEditingController();
  String _q = '';
  String _kind = 'all'; // all | lost | notinterested
  bool _candidateOnly = false;
  bool _mineOnly = false;
  bool _lateOnly = false;
  bool _unassignedOnly = false;
  bool _uncontactedOnly = false;
  String _sortBy = 'value'; // value | recent | days | followup
  DateTime? _closedFrom;
  DateTime? _closedTo;
  bool _showDate = false;

  // Selected for modals
  Map<String, dynamic>? _sel;
  bool _showContact = false;
  bool _showHistory = false;
  bool _showRevive = false;
  String? _errorMsg;
  String? _successMsg;

  // Contact form
  String _channel = 'اتصال';
  String _outcome = 'تم التواصل';
  final _summaryCtrl = TextEditingController();
  DateTime? _followUp;

  // Revive form
  bool _same = true;
  int _revStageId = 0;
  final _revValueCtrl = TextEditingController();
  final _revProductCtrl = TextEditingController();
  final _revNotesCtrl = TextEditingController();

  bool get _isDark => ThemeService().isDarkMode;
  final _perms = PermissionService();

  bool get _canView => _perms.canViewLostRecovery;
  bool get _canRevive => _perms.canReviveLostOpportunity;
  bool get _canLogContact => _perms.canLogLostRecoveryContact;

  bool get _hasActiveFilters =>
      _q.trim().isNotEmpty ||
      _kind != 'all' ||
      _candidateOnly ||
      _lateOnly ||
      _mineOnly ||
      _unassignedOnly ||
      _uncontactedOnly ||
      _closedFrom != null ||
      _closedTo != null;

  int get _activeFilterCount {
    int c = 0;
    if (_q.trim().isNotEmpty) c++;
    if (_kind != 'all') c++;
    if (_candidateOnly) c++;
    if (_lateOnly) c++;
    if (_mineOnly) c++;
    if (_unassignedOnly) c++;
    if (_uncontactedOnly) c++;
    if (_closedFrom != null) c++;
    if (_closedTo != null) c++;
    return c;
  }

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      _q = _searchCtrl.text;
    });
    _bootstrap();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _summaryCtrl.dispose();
    _revValueCtrl.dispose();
    _revProductCtrl.dispose();
    _revNotesCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() => _loading = true);
    try {
      await RecoveryService.runMaintenance();
      final results = await Future.wait([
        RecoveryService.getStats(),
        RecoveryService.getQueue(
          search: _q,
          kind: _kind,
          candidateOnly: _candidateOnly,
          mineOnly: _mineOnly,
          lateOnly: _lateOnly,
          unassignedOnly: _unassignedOnly,
          uncontactedOnly: _uncontactedOnly,
          sortBy: _sortBy,
          pageIndex: 1,
          pageSize: 12,
          username: widget.username,
        ),
        RecoveryService.getLateCount(),
        RecoveryService.getUnprocessedCount(),
        RecoveryService.getStages(),
        RecoveryService.getCurrentEmployeeId(widget.username),
      ]);
      if (!mounted) return;
      setState(() {
        _stats = results[0] as Map<String, dynamic>;
        final queue = results[1] as Map<String, dynamic>;
        _items = (queue['Items'] as List?) ?? [];
        _total = queue['TotalCount'] ?? 0;
        _page = queue['PageIndex'] ?? 1;
        _hasMore = queue['HasMore'] ?? false;
        _lateCount = results[2] as int;
        _pendingNew = results[3] as int;
        _stages = results[4] as List<dynamic>;
        _myEmpId = results[5] as int;
        if (_stages.isNotEmpty && _revStageId == 0) {
          _revStageId =
              _stages.first['StageID'] ?? _stages.first['StageId'] ?? 0;
        }
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _applyFilters() async {
    setState(() => _searching = true);
    try {
      final queue = await RecoveryService.getQueue(
        search: _q,
        kind: _kind,
        candidateOnly: _candidateOnly,
        mineOnly: _mineOnly,
        lateOnly: _lateOnly,
        unassignedOnly: _unassignedOnly,
        uncontactedOnly: _uncontactedOnly,
        sortBy: _sortBy,
        closedFrom: _closedFrom != null
            ? DateFormat('yyyy-MM-dd').format(_closedFrom!)
            : null,
        closedTo: _closedTo != null
            ? DateFormat('yyyy-MM-dd').format(_closedTo!)
            : null,
        pageIndex: 1,
        pageSize: 12,
        username: widget.username,
      );
      if (!mounted) return;
      setState(() {
        _items = (queue['Items'] as List?) ?? [];
        _total = queue['TotalCount'] ?? 0;
        _page = queue['PageIndex'] ?? 1;
        _hasMore = queue['HasMore'] ?? false;
      });
      // Refresh stats & counts
      final stats = await RecoveryService.getStats();
      final late = await RecoveryService.getLateCount();
      if (mounted)
        setState(() {
          _stats = stats;
          _lateCount = late;
        });
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _loadMore() async {
    if (_busy || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final queue = await RecoveryService.getQueue(
        search: _q,
        kind: _kind,
        candidateOnly: _candidateOnly,
        mineOnly: _mineOnly,
        lateOnly: _lateOnly,
        unassignedOnly: _unassignedOnly,
        uncontactedOnly: _uncontactedOnly,
        sortBy: _sortBy,
        closedFrom: _closedFrom != null
            ? DateFormat('yyyy-MM-dd').format(_closedFrom!)
            : null,
        closedTo: _closedTo != null
            ? DateFormat('yyyy-MM-dd').format(_closedTo!)
            : null,
        pageIndex: _page + 1,
        pageSize: 12,
        username: widget.username,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll((queue['Items'] as List?) ?? []);
        _total = queue['TotalCount'] ?? _total;
        _page = queue['PageIndex'] ?? _page + 1;
        _hasMore = queue['HasMore'] ?? false;
      });
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _clearAllFilters() {
    setState(() {
      _q = '';
      _searchCtrl.clear();
      _kind = 'all';
      _candidateOnly = false;
      _lateOnly = false;
      _mineOnly = false;
      _unassignedOnly = false;
      _uncontactedOnly = false;
      _sortBy = 'value';
      _closedFrom = null;
      _closedTo = null;
      _showDate = false;
    });
    _applyFilters();
  }

  Future<void> _call(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _wa(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    var p = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (p.startsWith('0')) p = '2$p';
    final uri = Uri.parse('https://wa.me/$p');
    if (await canLaunchUrl(uri))
      await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _openOpp(int oppId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OpportunityDetailsScreen(
          opportunityId: oppId,
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
  }

  void _openClient(int partyId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClientCardScreen(
          userId: widget.userId,
          username: widget.username,
          initialPartyId: partyId,
        ),
      ),
    );
  }

  // ── Contact modal
  void _openContact(Map<String, dynamic> it) {
    setState(() {
      _sel = it;
      _channel = 'اتصال';
      _outcome = 'تم التواصل';
      _summaryCtrl.clear();
      _followUp = null;
      _errorMsg = null;
      _showContact = true;
    });
  }

  Future<void> _submitContact() async {
    if (_sel == null) return;
    if (_summaryCtrl.text.trim().isEmpty) {
      setState(() => _errorMsg = 'اكتب ملخص التواصل أولاً');
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await RecoveryService.logContact(
        opportunityId: _sel!['OpportunityId'] ?? _sel!['OpportunityID'] ?? 0,
        partyId: _sel!['PartyId'] ?? _sel!['PartyID'] ?? 0,
        channel: _channel,
        outcome: _outcome,
        summary: _summaryCtrl.text.trim(),
        nextFollowUpDate: _followUp,
        userName: widget.username,
      );
      final ok = res['success'] == true;
      if (ok) {
        setState(() {
          _showContact = false;
          _sel = null;
          _successMsg = res['message'] ?? 'تم تسجيل المحاولة';
        });
        await _applyFilters();
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) setState(() => _successMsg = null);
        });
      } else {
        setState(() => _errorMsg = res['message'] ?? 'فشل');
      }
    } catch (e) {
      setState(() => _errorMsg = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── History modal
  Future<void> _openHistory(Map<String, dynamic> it) async {
    setState(() {
      _sel = it;
      _history = [];
      _errorMsg = null;
      _showHistory = true;
      _busy = true;
    });
    try {
      final h = await RecoveryService.getHistory(
        it['OpportunityId'] ?? it['OpportunityID'] ?? 0,
      );
      if (mounted) setState(() => _history = h);
    } catch (e) {
      if (mounted) setState(() => _errorMsg = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Revive modal
  void _openRevive(Map<String, dynamic> it) {
    setState(() {
      _sel = it;
      _same = true;
      _revStageId = _stages.isNotEmpty
          ? (_stages.first['StageID'] ?? _stages.first['StageId'] ?? 0)
          : 0;
      _revValueCtrl.text = '${it['ExpectedValue'] ?? ''}';
      _revProductCtrl.text = '${it['InterestedProduct'] ?? ''}';
      _revNotesCtrl.clear();
      _errorMsg = null;
      _showRevive = true;
    });
  }

  Future<void> _submitRevive() async {
    if (_sel == null) return;
    if (_revStageId == 0) {
      setState(() => _errorMsg = 'اختر المرحلة الجديدة');
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await RecoveryService.revive(
        opportunityId: _sel!['OpportunityId'] ?? _sel!['OpportunityID'] ?? 0,
        sameOpportunity: _same,
        newStageId: _revStageId,
        expectedValue: double.tryParse(_revValueCtrl.text),
        nextFollowUpDate: DateTime.now().add(const Duration(days: 3)),
        newInterestedProduct: _same ? null : _revProductCtrl.text.trim(),
        notes: _revNotesCtrl.text.trim().isEmpty
            ? null
            : _revNotesCtrl.text.trim(),
        userName: widget.username,
      );
      final ok = res['success'] == true;
      if (ok) {
        setState(() {
          _showRevive = false;
          _sel = null;
          _successMsg = res['message'] ?? 'تم الاسترداد';
        });
        await _applyFilters();
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) setState(() => _successMsg = null);
        });
      } else {
        setState(() => _errorMsg = res['message'] ?? 'فشل');
      }
    } catch (e) {
      setState(() => _errorMsg = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _money(dynamic v) {
    if (v == null) return '—';
    try {
      final numericValue = v is num ? v : double.tryParse('$v') ?? 0;
      return '${NumberFormat('#,###').format(numericValue)} ج.م';
    } catch (_) {
      return '$v';
    }
  }

  Color _hexToColor(String? hex) {
    if (hex == null || hex.isEmpty) return AppColors.neutralLight;
    var h = hex.replaceAll('#', '');
    if (h.length == 6) h = 'FF$h';
    try {
      return Color(int.parse(h, radix: 16));
    } catch (_) {
      return AppColors.neutralLight;
    }
  }

  /// مدخلات slate بأيقونة ذهبية داكنة وتركيز ذهبي — لغة طلب إذن.
  InputDecoration _inputDecoration(
    IconData icon, {
    String? label,
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(
        color: AppColors.textSecondary(_isDark),
        fontSize: 11.5,
      ),
      hintStyle: TextStyle(
        color: AppColors.textSecondary(_isDark),
        fontSize: 12,
      ),
      prefixIcon: Icon(icon, color: AppColors.goldDark, size: 19),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor:
          _isDark ? Colors.white.withValues(alpha: 0.03) : AppPalette.slate50,
      border: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  /// حبة زجاجية داخل الهيرو — لغة طلب إذن.
  Widget _glassPill(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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

  /// بلاطة اختيار: مختارها نافي بحد ذهبي وعلامة ذهبية.
  Widget _choiceTile(
    String label,
    IconData icon,
    bool selected,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.navy
              : (_isDark
                    ? Colors.white.withValues(alpha: 0.03)
                    : AppPalette.slate50),
          borderRadius: AppRadius.all(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.divider(_isDark),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : AppColors.text(_isDark),
                ),
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: AppColors.gold,
              ),
          ],
        ),
      ),
    );
  }

  /// رأس نافذة إجراء: شريط نافي بأيقونة ذهبية وعنوان/وصف.
  Widget _modalHeader(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onClose,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.2),
              borderRadius: AppRadius.all(AppRadius.xs),
            ),
            child: Icon(icon, color: AppColors.gold, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: Colors.white,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_LostRecovery'),
        backgroundColor: _isDark ? AppPalette.navyInk : AppPalette.slate100,
        body: Stack(
          children: [
            NestedScrollView(
              headerSliverBuilder: (ctx, inner) => [
                SliverAppBar(
                  leading: const AppDrawerMenuButton(),
                  pinned: true,
                  expandedHeight: 320,
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  title: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.2),
                          borderRadius: AppRadius.all(AppRadius.xs),
                        ),
                        child: const Icon(
                          Icons.restart_alt_rounded,
                          color: AppColors.gold,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'استرداد الفرص الخاسرة',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              'وحدة متابعة العملاء',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: _loading ? null : _bootstrap,
                    ),
                    IconButton(
                      tooltip: 'تقرير الاسترداد الشامل',
                      icon: const Icon(
                        Icons.assessment_rounded,
                        color: Colors.white,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => LostRecoveryReportScreen(
                              userId: widget.userId,
                              username: widget.username,
                            ),
                          ),
                        );
                      },
                    ),
                    Container(
                      margin: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 8,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: AppRadius.all(AppRadius.pill),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$_total فرصة',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                  ],
                  flexibleSpace: FlexibleSpaceBar(background: _buildHero()),
                ),
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      if (_successMsg != null)
                        Container(
                          margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppStatus.profit,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _successMsg!,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => setState(() => _successMsg = null),
                                child: const Icon(
                                  Icons.close,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (_errorMsg != null &&
                          !_showContact &&
                          !_showHistory &&
                          !_showRevive)
                        InkWell(
                          onTap: () => setState(() => _errorMsg = null),
                          child: Container(
                            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.error.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: AppColors.error,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMsg!,
                                    style: TextStyle(
                                      color: AppColors.error,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_pendingNew > 0 && !_loading)
                        Container(
                          margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.info.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.info.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.notification_important_outlined,
                                color: AppColors.info,
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'يوجد $_pendingNew فرصة خاسرة جديدة بانتظار الاستقبال',
                                  style: TextStyle(
                                    color: AppColors.info,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.gold,
                                  foregroundColor: AppColors.navy,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () async {
                                  setState(() => _pendingNew = 0);
                                  await _bootstrap();
                                },
                                child: Text(
                                  'استقبال الآن',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () =>
                                    setState(() => _pendingNew = 0),
                                color: AppColors.info,
                              ),
                            ],
                          ),
                        ),
                      _buildKpis(),
                      _buildFilters(),
                      if (_searching)
                        Container(
                          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.lightBackground,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppStatus.editPending.withValues(
                                alpha: 0.3,
                              ),
                              style: BorderStyle.solid,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.gold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'جارٍ البحث وتحديث القائمة...',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.neutral,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              body: _loading
                  ? const AppLoading()
                  : _items.isEmpty
                  ? _buildEmpty()
                  : RefreshIndicator(
                      color: AppColors.gold,
                      onRefresh: _applyFilters,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
                        itemCount: _items.length + (_hasMore ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (i == _items.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Center(
                                child: _loadingMore
                                    ? CircularProgressIndicator(
                                        color: AppColors.gold,
                                      )
                                    : ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.gold,
                                          foregroundColor: AppColors.navy,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                        onPressed: _loadMore,
                                        child: Text(
                                          'تحميل المزيد',
                                          style: TextStyle(
                                            color: AppColors.navy,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                              ),
                            );
                          }
                          final raw = _items[i];
                          final item = raw is Map
                              ? Map<String, dynamic>.from(raw)
                              : <String, dynamic>{};
                          return _RecoveryCard(
                            item: item,
                            isDark: _isDark,
                            money: _money,
                            hexToColor: _hexToColor,
                            onCall: () => _call(item['Phone']),
                            onWa: () => _wa(item['Phone']),
                            onOpenOpp: () =>
                                _openOpp(item['OpportunityId'] ?? 0),
                            onOpenClient: () =>
                                _openClient(item['PartyId'] ?? 0),
                            onContact: _canLogContact
                                ? () => _openContact(item)
                                : null,
                            onRevive: _canRevive
                                ? () => _openRevive(item)
                                : null,
                            onHistory: () => _openHistory(item),
                          );
                        },
                      ),
                    ),
            ),
            if (_busy)
              Container(
                color: Colors.black38,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.card(_isDark),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: AppColors.gold),
                        const SizedBox(height: 12),
                        Text(
                          'جاري التنفيذ...',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // Modals
            if (_showContact && _sel != null) _buildContactModal(),
            if (_showRevive && _sel != null) _buildReviveModal(),
            if (_showHistory && _sel != null) _buildHistoryModal(),
          ],
        ),
      ),
    );
  }

  Widget _buildHero() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 64, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'إجمالي قيمة الفرص الخاسرة',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _money(_stats['LostValue']),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: AppColors.gold,
                            height: 1.15,
                          ),
                        ),
                        const Text(
                          'متابعة العملاء اللي وصلوا خسارة/غير مهتم وإعادتهم لدورة البيع',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white70,
                            height: 1.3,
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
                      children: [
                        Text(
                          '${_stats['LostCount']}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.1,
                          ),
                        ),
                        const Text(
                          'خاسرة بانتظار المتابعة',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.gold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              LayoutBuilder(
                builder: (context, constraints) {
                  final pillWidth = (constraints.maxWidth - 10) / 2;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: pillWidth,
                        child: _glassPill(
                          Icons.pending_actions_rounded,
                          'بانتظار التوزيع',
                          '${_stats['UnassignedCount']}',
                        ),
                      ),
                      SizedBox(
                        width: pillWidth,
                        child: _glassPill(
                          Icons.restart_alt_rounded,
                          'استُرد هذا الشهر',
                          '${_stats['RevivedThisMonth']}',
                        ),
                      ),
                      SizedBox(
                        width: pillWidth,
                        child: _glassPill(
                          Icons.phone_outlined,
                          'لم يُتواصل بعد',
                          '${_stats['UncontactedCount']}',
                        ),
                      ),
                      SizedBox(
                        width: pillWidth,
                        child: _glassPill(
                          Icons.schedule_rounded,
                          'متابعة متأخرة',
                          '$_lateCount',
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpis() {
    return Container(
      color: _isDark ? AppPalette.navyInk : AppPalette.slate100,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _kpiCard(
              Icons.trending_down_rounded,
              '${_stats['LostCount']}',
              'خاسرة بانتظار المتابعة',
              AppColors.error,
              _kind == 'all' &&
                  !_unassignedOnly &&
                  !_uncontactedOnly &&
                  !_candidateOnly &&
                  !_lateOnly &&
                  !_mineOnly,
              () {
                setState(() {
                  _kind = 'all';
                  _candidateOnly = false;
                  _lateOnly = false;
                  _mineOnly = false;
                  _unassignedOnly = false;
                  _uncontactedOnly = false;
                });
                _applyFilters();
              },
            ),
            _kpiCard(
              Icons.payments_outlined,
              _money(_stats['LostValue']),
              'إجمالي القيمة',
              AppStatus.editPending,
              false,
              () {
                setState(() => _sortBy = 'value');
                _applyFilters();
              },
            ),
            _kpiCard(
              Icons.pending_actions_rounded,
              '${_stats['UnassignedCount']}',
              'بانتظار التوزيع',
              AppStatus.overdue,
              _unassignedOnly,
              () {
                setState(() {
                  _unassignedOnly = !_unassignedOnly;
                  if (_unassignedOnly) _uncontactedOnly = false;
                });
                _applyFilters();
              },
            ),
            _kpiCard(
              Icons.restart_alt_rounded,
              '${_stats['RevivedThisMonth']}',
              'استُرد هذا الشهر',
              AppStatus.profit,
              false,
              () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LostRecoveryReportScreen(
                      userId: widget.userId,
                      username: widget.username,
                    ),
                  ),
                );
              },
            ),
            _kpiCard(
              Icons.phone_outlined,
              '${_stats['UncontactedCount']}',
              'لم يُتواصل بعد',
              AppStatus.editPending,
              _uncontactedOnly,
              () {
                setState(() {
                  _uncontactedOnly = !_uncontactedOnly;
                  if (_uncontactedOnly) _unassignedOnly = false;
                });
                _applyFilters();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiCard(
    IconData icon,
    String val,
    String label,
    Color c,
    bool selected,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: InkWell(
        borderRadius: AppRadius.all(AppRadius.md),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 150,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.navy
                : (_isDark ? AppPalette.slate800 : Colors.white),
            borderRadius: AppRadius.all(AppRadius.md),
            border: Border.all(
              color: selected ? AppColors.gold : AppColors.divider(_isDark),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.16),
                      borderRadius: AppRadius.all(AppRadius.sm),
                    ),
                    child: Icon(
                      icon,
                      color: selected ? AppColors.gold : AppColors.goldDark,
                      size: 19,
                    ),
                  ),
                  const Spacer(),
                  if (selected)
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: AppColors.gold,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              AmountText(
                value: val,
                size: 15,
                color: selected ? Colors.white : AppColors.text(_isDark),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? Colors.white70
                      : AppColors.textSecondary(_isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: _isDark ? AppPalette.slate800 : Colors.white,
        borderRadius: AppRadius.all(AppRadius.xxl),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'البحث والفلاتر',
            icon: Icons.search_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) {
                    _q = v;
                    Future.delayed(const Duration(milliseconds: 350), () {
                      if (_q == v) _applyFilters();
                    });
                  },
                  onSubmitted: (_) => _applyFilters(),
                  style: const TextStyle(fontSize: 13),
                  decoration: _inputDecoration(
                    Icons.search_rounded,
                    hint: 'ابحث بالعميل أو الهاتف...',
                    suffixIcon: _q.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              _q = '';
                              _applyFilters();
                            },
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: _isDark
                      ? Colors.white.withValues(alpha: 0.03)
                      : AppPalette.slate50,
                  borderRadius: AppRadius.all(AppRadius.md),
                  border: Border.all(color: AppColors.divider(_isDark)),
                ),
                child: DropdownButton<String>(
                  value: _sortBy,
                  underline: const SizedBox.shrink(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.text(_isDark),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'value',
                      child: Text(
                        'الأعلى قيمة',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'recent',
                      child: Text(
                        'الأحدث خسارة',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'days',
                      child: Text(
                        'الأقدم خسارة',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'followup',
                      child: Text(
                        'الأقرب متابعة',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _sortBy = v);
                    _applyFilters();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('الكل', _kind == 'all', () {
                  setState(() => _kind = 'all');
                  _applyFilters();
                }),
                _chip('خسارة', _kind == 'lost', () {
                  setState(() => _kind = 'lost');
                  _applyFilters();
                }),
                _chip('غير مهتم', _kind == 'notinterested', () {
                  setState(() => _kind = 'notinterested');
                  _applyFilters();
                }),
                _chip('مرشحة للاسترداد', _candidateOnly, () {
                  setState(() => _candidateOnly = !_candidateOnly);
                  _applyFilters();
                }, isSpecial: true),
                _chip(
                  'متأخرة${_lateCount > 0 ? ' ($_lateCount)' : ''}',
                  _lateOnly,
                  () {
                    setState(() => _lateOnly = !_lateOnly);
                    _applyFilters();
                  },
                  isLate: true,
                ),
                if (_myEmpId > 0)
                  _chip('قضاياي', _mineOnly, () {
                    setState(() => _mineOnly = !_mineOnly);
                    _applyFilters();
                  }),
                _chip(
                  'تاريخ الإغلاق${(_closedFrom != null || _closedTo != null) ? ' محدد' : ''}',
                  _closedFrom != null || _closedTo != null || _showDate,
                  () {
                    setState(() => _showDate = !_showDate);
                  },
                ),
                if (_hasActiveFilters)
                  _chip(
                    'مسح الكل ($_activeFilterCount)',
                    false,
                    _clearAllFilters,
                    isClear: true,
                  ),
              ],
            ),
          ),
          if (_showDate) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.inputFill(_isDark),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.45),
                  style: BorderStyle.solid,
                ),
              ),
              child: Row(
                children: [
                  Text(
                    'تاريخ الإغلاق',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.goldDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('من', style: TextStyle(fontSize: 11)),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                        initialDate: _closedFrom ?? DateTime.now(),
                      );
                      if (d != null) {
                        setState(() => _closedFrom = d);
                        _applyFilters();
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.lightDivider),
                      ),
                      child: Text(
                        _closedFrom == null
                            ? 'اختر'
                            : DateFormat('d MMMM yyyy', 'ar').format(_closedFrom!),
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('إلى', style: TextStyle(fontSize: 11)),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                        initialDate: _closedTo ?? DateTime.now(),
                      );
                      if (d != null) {
                        setState(() => _closedTo = d);
                        _applyFilters();
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.lightDivider),
                      ),
                      child: Text(
                        _closedTo == null
                            ? 'اختر'
                            : DateFormat('d MMMM yyyy', 'ar').format(_closedTo!),
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_closedFrom != null || _closedTo != null)
                    InkWell(
                      onTap: () {
                        setState(() {
                          _closedFrom = null;
                          _closedTo = null;
                        });
                        _applyFilters();
                      },
                      child: Text(
                        'مسح التواريخ',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => setState(() => _showDate = false),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(
    String label,
    bool selected,
    VoidCallback onTap, {
    bool isSpecial = false,
    bool isLate = false,
    bool isClear = false,
  }) {
    final Color bg;
    final Color fg;
    final Color border;
    if (isClear) {
      bg = AppColors.error.withValues(alpha: 0.10);
      fg = AppColors.error;
      border = AppColors.error.withValues(alpha: 0.35);
    } else if (selected) {
      bg = AppColors.navy;
      fg = Colors.white;
      border = AppColors.gold;
    } else if (isSpecial) {
      bg = AppColors.gold.withValues(alpha: 0.14);
      fg = AppColors.goldDark;
      border = AppColors.gold.withValues(alpha: 0.45);
    } else {
      bg = _isDark ? Colors.white.withValues(alpha: 0.03) : AppPalette.slate50;
      fg = AppColors.text(_isDark);
      border = AppColors.divider(_isDark);
    }

    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: InkWell(
        borderRadius: AppRadius.all(AppRadius.pill),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadius.all(AppRadius.pill),
            border: Border.all(color: border, width: selected ? 1.4 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: AppColors.gold,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    if (_hasActiveFilters) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.search_off_rounded,
                  size: 40,
                  color: AppColors.gold,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'لا توجد نتائج مطابقة للبحث أو الفلاتر الحالية',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'جرّب تعديل كلمات البحث أو إلغاء بعض الفلاتر',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.neutral,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _clearAllFilters,
                child: Text(
                  'مسح الفلاتر والبحث',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppStatus.editPending.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.inbox_rounded,
                size: 40,
                color: AppStatus.editPending,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'لا توجد فرص خاسرة مطابقة',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'لو فيه فرصة اتقفلت بخسارة هتظهر هنا تلقائياً وبيتواصل معاها فريق خدمة العملاء',
              style: TextStyle(fontSize: 12, color: AppColors.neutral),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _bootstrap,
              icon: const Icon(Icons.refresh_rounded, color: AppColors.goldDark),
              label: Text('فحص الخسائر الجديدة', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactModal() {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(16),
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 520),
          decoration: BoxDecoration(
            color: _isDark ? AppPalette.slate800 : Colors.white,
            borderRadius: AppRadius.all(AppRadius.xxl),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _modalHeader(
                  Icons.phone_in_talk_rounded,
                  'تسجيل محاولة تواصل',
                  'استرداد الفرص الخاسرة',
                  () => setState(() {
                    _showContact = false;
                    _sel = null;
                  }),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _isDark
                              ? Colors.white.withValues(alpha: 0.03)
                              : AppPalette.slate50,
                          borderRadius: AppRadius.all(AppRadius.md),
                          border: Border.all(
                            color: AppColors.divider(_isDark),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${_sel!['ClientName']} • #OP-${_sel!['OpportunityId']} • مغلق منذ ${_sel!['DaysSinceClosed']} يوم',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'قناة التواصل',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _choiceTile(
                              'اتصال',
                              Icons.call_rounded,
                              _channel == 'اتصال',
                              () => setState(() => _channel = 'اتصال'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _choiceTile(
                              'واتساب',
                              Icons.chat_rounded,
                              _channel == 'واتساب',
                              () => setState(() => _channel = 'واتساب'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _choiceTile(
                              'زيارة',
                              Icons.person_rounded,
                              _channel == 'زيارة',
                              () => setState(() => _channel = 'زيارة'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _choiceTile(
                              'بريد',
                              Icons.notes_rounded,
                              _channel == 'بريد',
                              () => setState(() => _channel = 'بريد'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'ملخص التواصل / نتيجة المكالمة',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _summaryCtrl,
                        maxLines: 3,
                        style: const TextStyle(fontSize: 13),
                        decoration: _inputDecoration(
                          Icons.edit_note_rounded,
                          hint:
                              'مثال: تحدثت مع المدير المالي، طلب عرضًا جديدًا بخصم 10%...',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'نتيجة التواصل *',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _choiceTile(
                              'تم التواصل',
                              Icons.check_circle_rounded,
                              _outcome == 'تم التواصل',
                              () => setState(() => _outcome = 'تم التواصل'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _choiceTile(
                              'لم يرد',
                              Icons.phone_outlined,
                              _outcome == 'لم يرد',
                              () => setState(() => _outcome = 'لم يرد'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _choiceTile(
                              'طلب مهلة',
                              Icons.schedule_rounded,
                              _outcome == 'طلب مهلة',
                              () => setState(() => _outcome = 'طلب مهلة'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _choiceTile(
                              'رفض نهائي',
                              Icons.cancel_rounded,
                              _outcome == 'رفض نهائي',
                              () => setState(() => _outcome = 'رفض نهائي'),
                            ),
                          ),
                        ],
                      ),
                      if (_outcome == 'رفض نهائي') ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.error.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 16,
                                color: AppColors.error,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'تنبيه: باختيار \"رفض نهائي\" تُغلق فرصة الاسترداد نهائياً ولا تظهر في القائمة مرة أخرى',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.error,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        'موعد المتابعة القادمة (اختياري)',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(
                              const Duration(days: 90),
                            ),
                            initialDate: DateTime.now().add(
                              const Duration(days: 1),
                            ),
                          );
                          if (d != null) setState(() => _followUp = d);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _isDark
                                ? Colors.white.withValues(alpha: 0.03)
                                : AppPalette.slate50,
                            border: Border.all(
                              color: AppColors.divider(_isDark),
                            ),
                            borderRadius: AppRadius.all(AppRadius.md),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.event_rounded,
                                size: 18,
                                color: AppColors.goldDark,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _followUp == null
                                    ? 'اختر تاريخ المتابعة'
                                    : DateFormat('d MMMM yyyy', 'ar')
                                          .format(_followUp!),
                                style: TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_errorMsg != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _errorMsg!,
                            style: TextStyle(
                              color: AppColors.error,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => setState(() {
                                _showContact = false;
                                _sel = null;
                              }),
                              style: OutlinedButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              child: Text('إلغاء', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _busy ? null : _submitContact,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.gold,
                                foregroundColor: AppColors.navy,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              child: _busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.navy,
                                      ),
                                    )
                                  : Text(
                                      'حفظ المحاولة',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReviveModal() {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(16),
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 560),
          decoration: BoxDecoration(
            color: _isDark ? AppPalette.slate800 : Colors.white,
            borderRadius: AppRadius.all(AppRadius.xxl),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _modalHeader(
                  Icons.restart_alt_rounded,
                  'العميل راجع — إعادة تفعيل',
                  'استرداد الفرص الخاسرة',
                  () => setState(() {
                    _showRevive = false;
                    _sel = null;
                  }),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.gold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          '${_sel!['ClientName']} عاد بعد خسارة #OP-${_sel!['OpportunityId']} بقيمة ${_money(_sel!['ExpectedValue'])}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.goldDark,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _choiceTile(
                              'نفس الفرصة — نفس الاحتياج والمنتج',
                              Icons.refresh_rounded,
                              _same,
                              () => setState(() => _same = true),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _choiceTile(
                              'فرصة جديدة — احتياج مختلف',
                              Icons.add_circle_outline_rounded,
                              !_same,
                              () => setState(() => _same = false),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'المرحلة الجديدة *',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                DropdownButtonFormField<int>(
                                  value: _revStageId == 0 ? null : _revStageId,
                                  decoration: _inputDecoration(
                                    Icons.restart_alt_rounded,
                                  ),
                                  items: _stages
                                      .map(
                                        (s) => DropdownMenuItem<int>(
                                          value: s['StageID'] ?? s['StageId'],
                                          child: Text(
                                            s['StageNameAr'] ??
                                                s['StageName'] ??
                                                '',
                                            style: TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) =>
                                      setState(() => _revStageId = v ?? 0),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'القيمة المتوقعة',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: _revValueCtrl,
                                  keyboardType: TextInputType.number,
                                  style: TextStyle(fontSize: 13),
                                  decoration: _inputDecoration(
                                    Icons.payments_outlined,
                                    hint: 'ج.م',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (!_same) ...[
                        const SizedBox(height: 12),
                        Text(
                          'المنتج / الخدمة المطلوبة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _revProductCtrl,
                          style: TextStyle(fontSize: 13),
                          decoration: _inputDecoration(Icons.notes_rounded, hint: 'مثال: نظام محاسبة لفرع جديد...'),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        'ملاحظات (اختياري)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _revNotesCtrl,
                        maxLines: 2,
                        style: TextStyle(fontSize: 13),
                        decoration: _inputDecoration(Icons.edit_note_rounded, hint: 'أي تفاصيل عن اتفاق العودة...'),
                      ),
                      if (_errorMsg != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _errorMsg!,
                            style: TextStyle(
                              color: AppColors.error,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => setState(() {
                                _showRevive = false;
                                _sel = null;
                              }),
                              style: OutlinedButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              child: Text('إلغاء', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _busy ? null : _submitRevive,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.gold,
                                foregroundColor: AppColors.navy,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              child: _busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      _same
                                          ? 'تفعيل الفرصة'
                                          : 'إنشاء فرصة جديدة',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryModal() {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(16),
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 600),
          decoration: BoxDecoration(
            color: _isDark ? AppPalette.slate800 : Colors.white,
            borderRadius: AppRadius.all(AppRadius.xxl),
          ),
          child: Column(
            children: [
              _modalHeader(
                Icons.history_rounded,
                'سجل التواصل بعد الخسارة',
                'استرداد الفرص الخاسرة',
                () => setState(() {
                  _showHistory = false;
                  _sel = null;
                }),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : AppPalette.slate50,
                    borderRadius: AppRadius.all(AppRadius.md),
                    border: Border.all(color: AppColors.divider(_isDark)),
                  ),
                  child: Text(
                    '${_sel!['ClientName']} • #OP-${_sel!['OpportunityId']} • مغلق منذ ${_sel!['DaysSinceClosed']} يوم${_sel!['RecoveryEmployeeName'] != null ? ' • المتابعة: ${_sel!['RecoveryEmployeeName']}' : ''}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _busy
                    ? Center(
                        child: CircularProgressIndicator(color: AppColors.gold),
                      )
                    : _history.isEmpty
                    ? Center(
                        child: Text(
                          'لا توجد محاولات تواصل مسجلة بعد الخسارة حتى الآن',
                          style: TextStyle(
                            color: AppColors.neutral,
                            fontSize: 12,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        itemCount: _history.length,
                        itemBuilder: (_, i) {
                          final h = Map<String, dynamic>.from(
                            _history[i] as Map,
                          );
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _isDark
                                  ? Colors.white.withValues(alpha: 0.03)
                                  : AppPalette.slate50,
                              borderRadius: AppRadius.all(AppRadius.md),
                              border: Border.all(
                                color: AppColors.divider(_isDark),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      h['Date'] != null
                                          ? DateFormat('d MMMM yyyy • h:mm a', 'ar')
                                                .format(
                                                  DateTime.tryParse(
                                                        h['Date'].toString(),
                                                      )?.toLocal() ??
                                                      DateTime.now(),
                                                )
                                          : '—',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textSecondary(_isDark),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (h['Channel'] != null)
                                      StatusBadge(
                                        label: '${h['Channel']}',
                                        color: AppColors.goldDark,
                                        small: true,
                                      ),
                                    const Spacer(),
                                    Text(
                                      '${h['EmployeeName'] ?? ''}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.neutral,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${h['Summary'] ?? ''}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      _showHistory = false;
                      _sel = null;
                    }),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text('إغلاق', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Card
class _RecoveryCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final bool isDark;
  final String Function(dynamic) money;
  final Color Function(String?) hexToColor;
  final VoidCallback onCall;
  final VoidCallback onWa;
  final VoidCallback onOpenOpp;
  final VoidCallback onOpenClient;
  final VoidCallback? onContact;
  final VoidCallback? onRevive;
  final VoidCallback onHistory;

  const _RecoveryCard({
    required this.item,
    required this.isDark,
    required this.money,
    required this.hexToColor,
    required this.onCall,
    required this.onWa,
    required this.onOpenOpp,
    required this.onOpenClient,
    this.onContact,
    this.onRevive,
    required this.onHistory,
  });

  String _dateAr(dynamic v, {bool withTime = false}) {
    if (v == null) return '';
    final dt = DateTime.tryParse(v.toString());
    if (dt == null) return '';
    return withTime
        ? DateFormat('d MMMM yyyy • h:mm a', 'ar').format(dt.toLocal())
        : DateFormat('d MMMM yyyy', 'ar').format(dt);
  }

  /// خلية بيانات معنونة في شبكة الكارت.
  Widget _cell(String label, Widget value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 2),
        value,
      ],
    );
  }

  Widget _cellText(String label, String value, {Color? color}) {
    return _cell(
      label,
      Text(
        value,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: color ?? AppColors.text(isDark),
          height: 1.35,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clientName = '${item['ClientName'] ?? '—'}';
    final phone = '${item['Phone'] ?? ''}';
    final stageName = '${item['StageNameAr'] ?? 'خسارة'}';
    final stageColor = hexToColor(item['StageColor']);
    final isCandidate =
        item['IsRecoveryCandidate'] == true || item['IsRecoveryCandidate'] == 1;
    final isNotInterested = item['IsNotInterested'] == true;
    final value = item['ExpectedValue'];
    final days = item['DaysSinceClosed'] ?? 0;
    final closedAt = _dateAr(item['ClosedAt']);
    final prevEmp = '${item['PreviousEmployeeName'] ?? ''}';
    final recEmp = '${item['RecoveryEmployeeName'] ?? ''}';
    final lostReason = '${item['LostReasonNameAr'] ?? ''}';
    final lostNotes = '${item['LostNotes'] ?? ''}';
    final lastCsSummary = '${item['LastCsSummary'] ?? ''}';
    final lastCsDate = _dateAr(item['LastCsDate'], withTime: true);
    final lastCsBy = '${item['LastCsBy'] ?? ''}';
    final nextFollow = _dateAr(item['NextFollowUpDate']);
    final isOverdue = item['IsFollowUpOverdue'] == true;
    final initials = clientName.trim().isEmpty
        ? '؟'
        : clientName.trim().substring(0, 1).toUpperCase();

    final cells = <Widget>[
      if (phone.isNotEmpty)
        _cell(
          'الهاتف',
          InkWell(
            onTap: onCall,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.phone_rounded,
                  size: 16,
                  color: AppColors.goldDark,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Directionality(
                    textDirection: ui.TextDirection.ltr,
                    child: Text(
                      phone,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text(isDark),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      _cell(
        'رقم الفرصة',
        InkWell(
          onTap: onOpenOpp,
          child: Text(
            '#OP-${item['OpportunityId']}',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: AppColors.goldDark,
              decoration: TextDecoration.underline,
              decorationStyle: TextDecorationStyle.dashed,
            ),
          ),
        ),
      ),
      _cellText('مغلق منذ', '$days يوم'),
      if (closedAt.isNotEmpty) _cellText('تاريخ الإغلاق', closedAt),
      if (prevEmp.isNotEmpty) _cellText('المندوب السابق', prevEmp),
      _cellText(
        'مسؤول الاسترداد',
        recEmp.isNotEmpty ? recEmp : 'سيُتابع تلقائياً',
      ),
      if (lostReason.isNotEmpty) _cellText('سبب الخسارة', lostReason),
      if (nextFollow.isNotEmpty)
        _cellText(
          'موعد المتابعة القادمة',
          isOverdue ? '$nextFollow • متأخرة' : nextFollow,
          color: isOverdue ? AppColors.error : null,
        ),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.slate800 : Colors.white,
        borderRadius: AppRadius.all(AppRadius.xxl),
        border: Border.all(
          color: isCandidate
              ? AppColors.gold.withValues(alpha: 0.55)
              : AppColors.divider(isDark),
          width: isCandidate ? 1.4 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: AppRadius.all(AppRadius.md),
                    border: Border.all(color: stageColor, width: 1.4),
                  ),
                  child: Center(
                    child: Text(
                      initials,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        clientName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: AppColors.text(isDark),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (isCandidate)
                            const StatusBadge(
                              label: 'قابل للاسترداد',
                              color: AppColors.goldDark,
                              small: true,
                            ),
                          StatusBadge(
                            label: stageName,
                            color: isNotInterested
                                ? AppColors.neutral
                                : AppColors.error,
                            small: true,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AmountText(
                      value: money(value),
                      size: 15,
                      color: isDark ? AppColors.gold : AppColors.navy,
                    ),
                    Text(
                      'قيمة متوقعة',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary(isDark),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            const AppSectionHeader(
              title: 'بيانات الفرصة',
              icon: Icons.notes_rounded,
            ),
            const SizedBox(height: AppSpacing.sm),
            LayoutBuilder(
              builder: (context, constraints) {
                final cellWidth = (constraints.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    for (final cell in cells)
                      SizedBox(width: cellWidth, child: cell),
                  ],
                );
              },
            ),
            if (lostNotes.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              _cellText('ملاحظات الخسارة', lostNotes),
            ],
            if (lastCsSummary.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.03)
                      : AppPalette.slate50,
                  borderRadius: AppRadius.all(AppRadius.md),
                  border: Border.all(color: AppColors.divider(isDark)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppSectionHeader(
                      title: 'آخر تواصل بعد الخسارة',
                      icon: Icons.phone_in_talk_rounded,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      lastCsSummary,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text(isDark),
                        height: 1.4,
                      ),
                    ),
                    if (lastCsDate.isNotEmpty || lastCsBy.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (lastCsDate.isNotEmpty) lastCsDate,
                          if (lastCsBy.isNotEmpty) lastCsBy,
                        ].join(' • '),
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary(isDark),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                AppIconChip(
                  icon: Icons.call_rounded,
                  color: AppColors.goldDark,
                  onTap: onCall,
                ),
                const SizedBox(width: 6),
                WhatsAppChip(onTap: onWa),
                const SizedBox(width: 6),
                AppIconChip(
                  icon: Icons.person_rounded,
                  color: AppColors.goldDark,
                  onTap: onOpenClient,
                ),
                const SizedBox(width: 6),
                AppIconChip(
                  icon: Icons.history_rounded,
                  color: AppColors.goldDark,
                  onTap: onHistory,
                ),
              ],
            ),
            if (onContact != null || onRevive != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (onContact != null)
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.navy,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: AppRadius.all(AppRadius.md),
                            side: const BorderSide(color: AppColors.gold),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: onContact,
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'سجّل محاولة تواصل',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (onContact != null && onRevive != null)
                    const SizedBox(width: 10),
                  if (onRevive != null)
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: AppColors.navy,
                          shape: RoundedRectangleBorder(
                            borderRadius: AppRadius.all(AppRadius.md),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: onRevive,
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'العميل راجع — استرداد',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
