import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../widgets/app_snackbar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/app_colors.dart';
import '../services/theme_service.dart';
import '../services/leads_service.dart';
import '../services/permission_service.dart';
import '../services/app_haptics.dart';
import '../features/home/widgets/staggered_reveal.dart';
import 'lead_detail_screen.dart';
import 'add_lead_screen.dart';
import 'dart:async';
import 'dart:convert';

import '../widgets/app_drawer.dart';
import '../widgets/design_kit.dart';
import '../services/design_tokens.dart';
class LeadsScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// My Leads mode (Blazor /crm/leads/my): locked to current employee.
  final bool myLeadsOnly;

  /// Optional custom app bar title.
  final String? title;

  const LeadsScreen({
    Key? key,
    required this.userId,
    required this.username,
    this.myLeadsOnly = false,
    this.title,
  }) : super(key: key);

  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends State<LeadsScreen> {
  bool _isLoading = true;
  bool _loadError = false;
  bool _actionBusy = false;
  bool _filtersReady = false;
  List<dynamic> _allLeads = [];
  List<dynamic> _leads = [];
  List<dynamic> _employees = [];
  List<String> _cities = [];
  List<String> _projectTypes = [];
  Map<String, dynamic> _serverStats = {};
  String _selectedStatus = 'الكل';
  String _sortBy = 'الأحدث';
  String _dateFilter = 'الكل';
  String _selectedCity = 'الكل';
  String _viewMode = 'cards'; // cards | grid | compact
  String _selectedProjectType = 'الكل';
  int? _selectedEmployeeId; // null = الكل
  // فلاتر المصدر والحملة (جديدة — زي بلازور)
  List<Map<String, dynamic>> _sources = [];
  List<Map<String, dynamic>> _adTypes = [];
  int? _selectedSourceId;   // null = الكل
  int? _selectedAdTypeId;   // null = الكل
  DateTimeRange? _customDateRange;
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  final _perms = PermissionService();

  String get _prefsKey => widget.myLeadsOnly
      ? 'my_leads_screen_filters_v1'
      : 'leads_screen_filters_v1';

  bool get _isMyLeads => widget.myLeadsOnly;

  bool get _canPickEmployee {
    if (_isMyLeads) return false;
    return _perms.isAdmin ||
        _perms.isSalesManager ||
        _perms.isGeneralManager ||
        _perms.canSeeAllSales;
  }

  String get _screenTitle {
    if (widget.title != null && widget.title!.trim().isNotEmpty) {
      return widget.title!;
    }
    if (_isMyLeads) return 'My Leads';
    return 'العملاء المحتملين';
  }

  bool get _canEditLead =>
      _perms.canEdit('frm_LeadsCRM') ||
      _perms.isAdmin ||
      _perms.isSalesManager ||
      _perms.isSales ||
      _perms.isGeneralManager;

  final List<Map<String, dynamic>> _statuses = [
    {'label': 'الكل', 'icon': Icons.all_inclusive, 'color': AppColors.neutral},
    {'label': 'جديد', 'icon': Icons.fiber_new_rounded, 'color': AppColors.info},
    {
      'label': 'تم التواصل',
      'icon': Icons.phone_callback,
      'color': AppColors.warning,
    },
    {
      'label': 'تم الإسناد',
      'icon': Icons.assignment_ind,
      'color': AppStatus.editPending,
    },
    {'label': 'محول', 'icon': Icons.check_circle, 'color': AppColors.success},
    {'label': 'مرفوض', 'icon': Icons.cancel, 'color': AppColors.error},
  ];

  final List<Map<String, dynamic>> _dateFilters = [
    {'label': 'الكل', 'icon': Icons.all_inclusive},
    {'label': 'اليوم', 'icon': Icons.today_rounded},
    {'label': 'آخر أسبوع', 'icon': Icons.date_range_rounded},
    {'label': 'آخر شهر', 'icon': Icons.calendar_month_rounded},
    {'label': 'مخصص', 'icon': Icons.edit_calendar_rounded},
  ];

  final List<String> _sortOptions = ['الأحدث', 'الأقدم', 'الاسم', 'الحالة'];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await Future.wait([
      _loadEmployees(),
      _loadFilterOptions(),
      _restoreFilters(),
    ]);

    // My Leads (Blazor /crm/leads/my): always lock to linked employee
    if (_isMyLeads) {
      _selectedEmployeeId = _perms.employeeId;
    } else {
      // All Leads: sales default to own scope; managers see all
      final bool canSeeAll = _canPickEmployee;
      if (!canSeeAll &&
          _selectedEmployeeId == null &&
          _perms.employeeId != null) {
        _selectedEmployeeId = _perms.employeeId;
      }
    }

    if (!mounted) return;
    setState(() => _filtersReady = true);
    await _fetchLeads();
  }

  Future<void> _loadEmployees() async {
    final list = await LeadsService.getEmployees();
    if (mounted) setState(() => _employees = list);
  }

  Future<void> _loadFilterOptions() async {
    final opts = await LeadsService.getFilterOptions();
    if (!mounted) return;
    setState(() {
      _cities = (opts['cities'] as List? ?? [])
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
      _projectTypes = (opts['projectTypes'] as List? ?? [])
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
    });

    // المصادر والحملات (من نفس جداول الفرص — زي بلازور)
    final sources = await LeadsService.getSources();
    final adTypes = await LeadsService.getAdTypes();
    if (!mounted) return;
    setState(() {
      _sources = sources;
      _adTypes = adTypes;
    });
  }

  Future<void> _restoreFilters() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final m = jsonDecode(raw);
      if (m is! Map) return;
      _selectedStatus = (m['status'] ?? 'الكل').toString();
      _sortBy = (m['sortBy'] ?? 'الأحدث').toString();
      _dateFilter = (m['dateFilter'] ?? 'الكل').toString();
      _selectedCity = (m['city'] ?? 'الكل').toString();
      _selectedProjectType = (m['projectType'] ?? 'الكل').toString();
      final vm = (m['viewMode'] ?? 'cards').toString();
      if (['cards', 'grid', 'compact'].contains(vm)) _viewMode = vm;
      final srcId = m['sourceId'];
      if (srcId is int) {
        _selectedSourceId = srcId;
      } else if (srcId != null) {
        _selectedSourceId = int.tryParse('$srcId');
      }
      final adId = m['adTypeId'];
      if (adId is int) {
        _selectedAdTypeId = adId;
      } else if (adId != null) {
        _selectedAdTypeId = int.tryParse('$adId');
      }
      final emp = m['employeeId'];
      if (emp == null) {
        _selectedEmployeeId = null;
      } else if (emp is int) {
        _selectedEmployeeId = emp;
      } else {
        _selectedEmployeeId = int.tryParse('$emp');
      }
      final search = (m['search'] ?? '').toString();
      if (search.isNotEmpty) _searchController.text = search;
      if (m['customFrom'] != null && m['customTo'] != null) {
        final from = DateTime.tryParse(m['customFrom'].toString());
        final to = DateTime.tryParse(m['customTo'].toString());
        if (from != null && to != null) {
          _customDateRange = DateTimeRange(start: from, end: to);
        }
      }
    } catch (e) {
      print('restore filters: $e');
    }
  }

  Future<void> _persistFilters() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode({
          'status': _selectedStatus,
          'sortBy': _sortBy,
          'dateFilter': _dateFilter,
          'city': _selectedCity,
          'projectType': _selectedProjectType,
          'viewMode': _viewMode,
          'sourceId': _selectedSourceId,
          'adTypeId': _selectedAdTypeId,
          'employeeId': _selectedEmployeeId,
          'search': _searchController.text.trim(),
          'customFrom': _customDateRange?.start.toIso8601String(),
          'customTo': _customDateRange?.end.toIso8601String(),
        }),
      );
    } catch (e) {
      print('persist filters: $e');
    }
  }

  Future<void> _launchTel(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _launchWa(String phone) async {
    var p = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (p.startsWith('00')) p = p.substring(2);
    if (p.startsWith('0')) p = '20${p.substring(1)}';
    final uri = Uri.parse('https://wa.me/$p');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _toast(String msg, {bool ok = true}) {
    if (!mounted) return;
    AppSnackbar.show(context, msg, type: AppSnackbar.typeFor(ok ? AppColors.success : AppColors.error), backgroundColor: ok ? AppColors.success : AppColors.error);
  }

  int? _leadIdOf(dynamic lead) {
    final id = lead['LeadId'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  Future<void> _openDetail(dynamic lead) async {
    final leadId = _leadIdOf(lead);
    if (leadId == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LeadDetailScreen(
          leadId: leadId,
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
    if (mounted) _fetchLeads();
  }

  Future<void> _quickAssign(dynamic lead) async {
    if (!_canEditLead || _actionBusy) return;
    final leadId = _leadIdOf(lead);
    if (leadId == null) return;
    if (_employees.isEmpty) await _loadEmployees();
    if (_employees.isEmpty) {
      _toast('لا يوجد موظفون متاحون', ok: false);
      return;
    }

    int? selected = lead['AssignedEmployeeId'] is int
        ? lead['AssignedEmployeeId'] as int
        : int.tryParse('${lead['AssignedEmployeeId'] ?? ''}');

    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                16 + MediaQuery.of(ctx).padding.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'إسناد Lead',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    lead['FullName'] ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: (MediaQuery.sizeOf(ctx).height * 0.42)
                        .clamp(0.0, 300.0),
                    child: ListView.builder(
                      itemCount: _employees.length,
                      itemBuilder: (_, i) {
                        final e = _employees[i] as Map;
                        final id = e['EmployeeId'] ?? e['EmployeeID'];
                        final idInt = id is int ? id : int.tryParse('$id');
                        return RadioListTile<int>(
                          value: idInt ?? -1,
                          groupValue: selected,
                          activeColor: AppColors.classicGold(
                            Theme.of(ctx).brightness == Brightness.dark,
                          ),
                          title: Text(
                            '${e['FullName']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13),
                          ),
                          onChanged: (v) => setModal(() => selected = v),
                        );
                      },
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text('إلغاء', style: TextStyle()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: selected == null
                              ? null
                              : () => Navigator.pop(ctx, true),
                          child: Text('حفظ', style: TextStyle()),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (ok != true || selected == null) return;
    setState(() => _actionBusy = true);
    final res = await LeadsService.updateLead(
      leadId: leadId,
      userName: widget.username,
      assignedEmployeeId: selected,
    );
    setState(() => _actionBusy = false);
    final success = res['success'] == true;
    _toast(success ? 'تم الإسناد' : (res['message'] ?? 'فشل'), ok: success);
    if (success) _fetchLeads();
  }

  Future<void> _quickConvert(dynamic lead) async {
    if (!_canEditLead || _actionBusy) return;
    final leadId = _leadIdOf(lead);
    if (leadId == null) return;
    if (!LeadsService.canConvert(Map<String, dynamic>.from(lead as Map))) {
      _toast('لازم يتم التواصل أولاً قبل التحويل', ok: false);
      return;
    }
    // Open detail convert is richer — but support quick path
    int? empId = lead['AssignedEmployeeId'] is int
        ? lead['AssignedEmployeeId'] as int
        : int.tryParse('${lead['AssignedEmployeeId'] ?? ''}');
    if (_employees.isEmpty) await _loadEmployees();

    final valueCtrl = TextEditingController();
    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'تحويل سريع لفرصة',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: empId,
                    isExpanded: true,
                    dropdownColor: AppColors.classicCard(
                      Theme.of(ctx).brightness == Brightness.dark,
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.classicText(
                        Theme.of(ctx).brightness == Brightness.dark,
                      ),
                    ),
                    decoration: InputDecoration(
                      labelText: 'الموظف *',
                      labelStyle: TextStyle(
                        color: AppColors.classicText2(
                          Theme.of(ctx).brightness == Brightness.dark,
                        ),
                      ),
                      filled: true,
                      fillColor: AppColors.classicInner(
                        Theme.of(ctx).brightness == Brightness.dark,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppColors.classicBorder(
                            Theme.of(ctx).brightness == Brightness.dark,
                          ),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppColors.classicBorder(
                            Theme.of(ctx).brightness == Brightness.dark,
                          ),
                        ),
                      ),
                    ),
                    items: _employees.map((e) {
                      final m = e as Map;
                      final id = m['EmployeeId'] ?? m['EmployeeID'];
                      final idInt = id is int ? id : int.tryParse('$id') ?? 0;
                      return DropdownMenuItem(
                        value: idInt,
                        child: Text(
                          '${m['FullName']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13),
                        ),
                      );
                    }).toList(),
                    onChanged: (v) => setModal(() => empId = v),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: valueCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'القيمة المتوقعة',
                      labelStyle: TextStyle(),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    style: TextStyle(),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text('إلغاء', style: TextStyle()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: empId == null
                              ? null
                              : () => Navigator.pop(ctx, true),
                          child: Text('تحويل', style: TextStyle()),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (go != true || empId == null) return;
    setState(() => _actionBusy = true);
    final res = await LeadsService.convertLeadToClient(
      leadId: leadId,
      userName: widget.username,
      employeeId: empId!,
      expectedValue: double.tryParse(valueCtrl.text) ?? 0,
    );
    setState(() => _actionBusy = false);
    final success = res['success'] == true;
    _toast(
      success ? (res['message'] ?? 'تم التحويل') : (res['message'] ?? 'فشل'),
      ok: success,
    );
    if (success) _fetchLeads();
  }

  Future<void> _quickReject(dynamic lead) async {
    if (!_canEditLead || _actionBusy) return;
    final leadId = _leadIdOf(lead);
    if (leadId == null) return;
    final status = '${lead['LeadStatus'] ?? ''}';
    if (status == LeadsService.statusRejected ||
        status == LeadsService.statusConverted) {
      _toast('لا يمكن رفض هذا الـ Lead', ok: false);
      return;
    }

    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          _perms.canRejectLeadDirectly ? 'رفض Lead' : 'طلب رفض Lead',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!_perms.canRejectLeadDirectly)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'سيتم إرسال طلب للمدير العام (GeneralManager) للموافقة على الرفض.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(c).brightness == Brightness.dark
                        ? AppColors.warningLight
                        : AppColors.goldDark,
                  ),
                ),
              ),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              style: TextStyle(),
              decoration: InputDecoration(
                labelText: 'سبب الرفض *',
                labelStyle: TextStyle(),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text('إلغاء', style: TextStyle()),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              _perms.canRejectLeadDirectly ? 'رفض' : 'إرسال الطلب',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final reason = reasonCtrl.text.trim();
    if (reason.isEmpty) {
      _toast('السبب مطلوب', ok: false);
      return;
    }

    setState(() => _actionBusy = true);
    Map<String, dynamic> res;
    if (_perms.canRejectLeadDirectly) {
      res = await LeadsService.updateLead(
        leadId: leadId,
        userName: widget.username,
        leadStatus: LeadsService.statusRejected,
        rejectedReason: reason,
        actorRole: _perms.role,
      );
    } else {
      res = await LeadsService.requestReject(
        leadId: leadId,
        userName: widget.username,
        reason: reason,
      );
    }
    setState(() => _actionBusy = false);
    final success = res['success'] == true;
    _toast(
      success ? (res['message'] ?? 'تم') : (res['message'] ?? 'فشل'),
      ok: success,
    );
    if (success) _fetchLeads();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (mounted) _fetchLeads();
    });
  }

  bool get _hasActiveFilters =>
      _selectedStatus != 'الكل' ||
      _searchController.text.trim().isNotEmpty ||
      _dateFilter != 'الكل' ||
      _selectedCity != 'الكل' ||
      _selectedProjectType != 'الكل' ||
      _selectedSourceId != null ||
      _selectedAdTypeId != null ||
      (_canPickEmployee && _selectedEmployeeId != null);

  int get _activeFilterCount {
    int count = 0;
    if (_selectedStatus != 'الكل') count++;
    if (_dateFilter != 'الكل') count++;
    if (_searchController.text.trim().isNotEmpty) count++;
    if (_selectedCity != 'الكل') count++;
    if (_selectedProjectType != 'الكل') count++;
    if (_selectedSourceId != null) count++;
    if (_selectedAdTypeId != null) count++;
    if (_canPickEmployee && _selectedEmployeeId != null) count++;
    return count;
  }

  String get _selectedEmployeeLabel {
    if (_selectedEmployeeId == null) return 'كل الموظفين';
    for (final e in _employees) {
      final m = e as Map;
      final id = m['EmployeeId'] ?? m['EmployeeID'];
      final idInt = id is int ? id : int.tryParse('$id');
      if (idInt == _selectedEmployeeId) {
        return '${m['FullName'] ?? 'موظف'}';
      }
    }
    return 'موظف #$_selectedEmployeeId';
  }

  void _clearAllFilters() {
    _searchController.clear();
    setState(() {
      _selectedStatus = 'الكل';
      _dateFilter = 'الكل';
      _customDateRange = null;
      _selectedCity = 'الكل';
      _selectedProjectType = 'الكل';
      _selectedSourceId = null;
      _selectedAdTypeId = null;
      // My Leads keeps employee lock
      if (_canPickEmployee) {
        _selectedEmployeeId = null;
      } else if (_isMyLeads) {
        _selectedEmployeeId = _perms.employeeId;
      }
      _sortBy = 'الأحدث';
    });
    _persistFilters();
    _fetchLeads();
  }

  /// فتح شاشة إضافة Lead يدوي (زي بلازور)
  Future<void> _openAddLead() async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddLeadScreen(
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
    // لو اتضاف Lead جديد → نحدّث القائمة فوراً
    if (added == true && mounted) {
      _fetchLeads();
    }
  }

  Future<void> _fetchLeads() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    await _persistFilters();

    String? dateFrom;
    String? dateTo;
    final now = DateTime.now();
    if (_dateFilter == 'اليوم') {
      dateFrom = DateTime(now.year, now.month, now.day).toIso8601String();
      dateTo = now.toIso8601String();
    } else if (_dateFilter == 'آخر أسبوع') {
      dateFrom = now.subtract(const Duration(days: 7)).toIso8601String();
      dateTo = now.toIso8601String();
    } else if (_dateFilter == 'آخر شهر') {
      dateFrom = now.subtract(const Duration(days: 30)).toIso8601String();
      dateTo = now.toIso8601String();
    } else if (_dateFilter == 'مخصص' && _customDateRange != null) {
      dateFrom = _customDateRange!.start.toIso8601String();
      dateTo = _customDateRange!.end.toIso8601String();
    }

    final city = _selectedCity == 'الكل' ? null : _selectedCity;
    final projectType = _selectedProjectType == 'الكل'
        ? null
        : _selectedProjectType;
    final srcId = _selectedSourceId;
    final adId = _selectedAdTypeId;
    final empId = _selectedEmployeeId;
    final search = _searchController.text.trim();

    // KPIs without status filter (but with other filters) + filtered list
    List<dynamic> results;
    try {
      results = await Future.wait([
      LeadsService.getLeads(
        search: search,
        employeeId: empId,
        city: city,
        projectType: projectType,
        sourceId: srcId,
        adTypeId: adId,
        dateFrom: dateFrom,
        dateTo: dateTo,
        limit: 200,
      ),
      LeadsService.getLeads(
        status: _selectedStatus == 'الكل' ? null : _selectedStatus,
        search: search,
        employeeId: empId,
        city: city,
        projectType: projectType,
        sourceId: srcId,
        adTypeId: adId,
        dateFrom: dateFrom,
        dateTo: dateTo,
        limit: 200,
      ),
      LeadsService.getStats(
        employeeId: empId,
        city: city,
        projectType: projectType,
        sourceId: srcId,
        adTypeId: adId,
        dateFrom: dateFrom,
        dateTo: dateTo,
      ),
    ]);

    if (!mounted) return;
    final allResult = results[0] as LeadsListResult;
    final filteredResult = results[1] as LeadsListResult;
    final stats = results[2] as Map<String, dynamic>;

    setState(() {
      _allLeads = allResult.items;
      _leads = List<dynamic>.from(filteredResult.items);
      _serverStats = stats;
      _sortLeads();
      _isLoading = false;
    });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = true;
      });
    }
  }

  int _kpiCount(String label) {
    if (label == 'الكل') {
      return _serverStats['totalLeads'] is int
          ? _serverStats['totalLeads'] as int
          : _allLeads.length;
    }
    final map = {
      'جديد': 'newLeads',
      'تم الإسناد': 'assignedLeads',
      'تم التواصل': 'contactedLeads',
      'محول': 'convertedLeads',
      'مرفوض': 'rejectedLeads',
    };
    final key = map[label];
    if (key != null && _serverStats[key] != null) {
      final v = _serverStats[key];
      if (v is int) return v;
      return int.tryParse('$v') ??
          _allLeads.where((l) => l['LeadStatus'] == label).length;
    }
    return _allLeads.where((l) => l['LeadStatus'] == label).length;
  }

  void _sortLeads() {
    switch (_sortBy) {
      case 'الأحدث':
        _leads.sort(
          (a, b) => (b['LeadDate'] ?? '').compareTo(a['LeadDate'] ?? ''),
        );
        break;
      case 'الأقدم':
        _leads.sort(
          (a, b) => (a['LeadDate'] ?? '').compareTo(b['LeadDate'] ?? ''),
        );
        break;
      case 'الاسم':
        _leads.sort(
          (a, b) => (a['FullName'] ?? '').compareTo(b['FullName'] ?? ''),
        );
        break;
      case 'الحالة':
        _leads.sort(
          (a, b) => (a['LeadStatus'] ?? '').compareTo(b['LeadStatus'] ?? ''),
        );
        break;
    }
  }

  List<dynamic> _applyDateFilter(List<dynamic> leads) {
    if (_dateFilter == 'الكل') return List.from(leads);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return leads.where((lead) {
      final dateStr = lead['LeadDate'] as String?;
      if (dateStr == null || dateStr.isEmpty) return false;

      DateTime? leadDate;
      try {
        leadDate = DateTime.tryParse(dateStr);
        if (leadDate == null) {
          final parts = dateStr.split('/');
          if (parts.length == 3) {
            leadDate = DateTime.tryParse('${parts[2]}-${parts[1]}-${parts[0]}');
          }
        }
      } catch (_) {}

      if (leadDate == null) return true;

      switch (_dateFilter) {
        case 'اليوم':
          return leadDate.year == today.year &&
              leadDate.month == today.month &&
              leadDate.day == today.day;
        case 'آخر أسبوع':
          return leadDate.isAfter(today.subtract(const Duration(days: 7)));
        case 'آخر شهر':
          return leadDate.isAfter(today.subtract(const Duration(days: 30)));
        case 'مخصص':
          if (_customDateRange == null) return true;
          final start = DateTime(
            _customDateRange!.start.year,
            _customDateRange!.start.month,
            _customDateRange!.start.day,
          );
          final end = DateTime(
            _customDateRange!.end.year,
            _customDateRange!.end.month,
            _customDateRange!.end.day,
            23,
            59,
            59,
          );
          return leadDate.isAfter(start.subtract(const Duration(seconds: 1))) &&
              leadDate.isBefore(end.add(const Duration(seconds: 1)));
        default:
          return true;
      }
    }).toList();
  }

  Future<void> _pickCustomDateRange() async {
    final isDark = ThemeService().isDarkMode;

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange:
          _customDateRange ??
          DateTimeRange(
            start: DateTime.now().subtract(const Duration(days: 30)),
            end: DateTime.now(),
          ),
      builder: (context, child) {
        return Theme(
          // البدء من ثيم التطبيق حتى يرث المنتقي خط إعدادات
          // المستخدم وحجمه، مع تجاوز الألوان فقط.
          data: isDark
              ? Theme.of(context).copyWith(
                  colorScheme: ColorScheme.dark(
                    primary: AppColors.infoLight,
                    onPrimary: AppColors.navyDark,
                    surface: AppColors.darkSurface,
                    onSurface: Colors.white,
                  ),
                  dialogBackgroundColor: AppColors.darkSurface,
                  textButtonTheme: TextButtonThemeData(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.infoLight,
                    ),
                  ),
                )
              : Theme.of(context).copyWith(
                  colorScheme: ColorScheme.light(
                    primary: AppColors.navy,
                    onPrimary: Colors.white,
                    surface: Colors.white,
                    onSurface: AppColors.navy,
                  ),
                  textButtonTheme: TextButtonThemeData(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.navy,
                    ),
                  ),
                ),
          child: Column(
            children: [
              const SizedBox(height: 30),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: child!,
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _customDateRange = picked;
        _dateFilter = 'مخصص';
      });
      _fetchLeads();
    }
  }


  // ── المنصة: تسمية عربية موحدة + أيقونة احترافية ──
  // القيمة تُطبَّع قبل المطابقة (trim + lowercase + إزالة مسافات/شرطات/
  // شرطات سفلية/نقاط + توحيد صور الهمزة والألف المقصورة والتاء المربوطة)
  // حتى لا تفلت أي صيغة: fb/FB/Facebook/فيسبوك كلها «فيسبوك»، وهكذا.
  // الاختصارات القصيرة تُطابَق بالمساواة الكاملة فقط حتى لا تلتقط قيمة
  // أخرى بالصدفة، وغير المعروف يظهر كما هو مع أيقونة عامة.
  ({FaIconData? fa, IconData icon, String label, Color color}) _platformOf(
      String raw) {
    var v = raw.trim().toLowerCase();
    v = v.replaceAll(RegExp(r'[\s\-_./]+'), '');
    v = v
        .replaceAll('إ', 'ا')
        .replaceAll('أ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه');
    bool isAny(List<String> ks) => ks.contains(v);
    bool has(List<String> ks) => ks.any(v.contains);
    if (isAny(['fb']) || has(['facebook', 'فيسبوك', 'meta', 'ميتا']))
      return (fa: FontAwesomeIcons.facebookF, icon: Icons.facebook, label: 'فيسبوك', color: const Color(0xFF1877F2));
    if (isAny(['ig']) || has(['instagram', 'insta', 'انستجرام', 'انستا']))
      return (fa: FontAwesomeIcons.instagram, icon: Icons.camera_alt_rounded, label: 'إنستجرام', color: const Color(0xFFE1306C));
    if (isAny(['wa']) || has(['whatsapp', 'واتساب', 'واتس']))
      return (fa: FontAwesomeIcons.whatsapp, icon: Icons.chat_rounded, label: 'واتساب', color: const Color(0xFF25D366));
    if (isAny(['tt']) || has(['tiktok', 'تيكتوك']))
      return (fa: FontAwesomeIcons.tiktok, icon: Icons.music_note_rounded, label: 'تيك توك', color: const Color(0xFF111111));
    if (has(['google', 'جوجل', 'قوقل']))
      return (fa: FontAwesomeIcons.google, icon: Icons.search_rounded, label: 'جوجل', color: const Color(0xFF4285F4));
    if (has(['snapchat', 'snap', 'سناب']))
      return (fa: FontAwesomeIcons.snapchat, icon: Icons.camera_rounded, label: 'سناب شات', color: const Color(0xFFB7A600));
    if (isAny(['tg']) || has(['telegram', 'تليجرام', 'تلغرام', 'تليغرام']))
      return (fa: FontAwesomeIcons.telegram, icon: Icons.send_rounded, label: 'تليجرام', color: const Color(0xFF229ED9));
    if (isAny(['yt']) || has(['youtube', 'يوتيوب']))
      return (fa: FontAwesomeIcons.youtube, icon: Icons.play_circle_rounded, label: 'يوتيوب', color: const Color(0xFFFF0000));
    if (isAny(['x', 'xcom']) || has(['twitter', 'تويتر']))
      return (fa: FontAwesomeIcons.xTwitter, icon: Icons.alternate_email_rounded, label: 'إكس', color: const Color(0xFF111111));
    if (isAny(['web']) || has(['website', 'موقع']))
      return (fa: FontAwesomeIcons.globe, icon: Icons.language_rounded, label: 'الموقع الإلكتروني', color: AppColors.navy);
    if (has(['manual', 'يدوي']))
      return (fa: null, icon: Icons.edit_note_rounded, label: 'إدخال يدوي', color: AppColors.navy);
    if (has(['phone', 'call', 'اتصال', 'هاتف', 'مكالمه']))
      return (fa: null, icon: Icons.call_rounded, label: 'اتصال هاتفي', color: AppColors.navy);
    return (fa: null, icon: Icons.public_rounded, label: raw.trim(), color: AppColors.navy);
  }

  // لون المنصة مع مراعاة التباين: الأسود/الكحلي يتحول لعاجي في الداكن
  Color _platformColor(
      ({FaIconData? fa, IconData icon, String label, Color color}) pl,
      bool isDark) {
    if (!isDark) return pl.color;
    final lum = pl.color.computeLuminance();
    if (lum < 0.08) return const Color(0xFFF7F1E5);
    // ألوان متوسطة العتمة (ذهبي غامق/أزرق) تُفتَّح تدريجيًا داكنًا
    if (lum < 0.18) return Color.lerp(pl.color, Colors.white, 0.35)!;
    return pl.color;
  }

  /// حبر دلالي بدرجته الليلية على الأسطح الداكنة؛ الفاتح كما هو
  /// (عدا الذهبي الصريح يُعمَّق نهارًا ليُقرأ على العاجي).
  Color _leadInk(Color color, bool isDark) {
    if (color == AppColors.gold) return AppColors.classicGold(isDark);
    if (!isDark) return color;
    if (color == AppColors.info) return AppColors.classicInfo(true);
    if (color == AppColors.warning || color == AppStatus.overdue) {
      return AppColors.classicWarning(true);
    }
    if (color == AppColors.success || color == AppStatus.profit) {
      return AppColors.classicSuccess(true);
    }
    if (color == AppColors.error) return AppColors.classicError(true);
    if (color == AppColors.neutral) return AppColors.classicText2(true);
    if (color == AppStatus.editPending) return AppPalette.purple200;
    if (color == AppColors.navy || color == AppColors.goldDark) {
      return AppColors.goldLight;
    }
    return color;
  }

  // أيقونة المنصة داخل مربع ثابت العرض حتى تصطف مع بقية أيقونات الخلايا
  Widget _platformIcon(
      ({FaIconData? fa, IconData icon, String label, Color color}) pl,
      double size,
      bool isDark) {
    final c = _platformColor(pl, isDark);
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: pl.fa != null
            ? FaIcon(pl.fa, size: size * 0.92, color: c)
            : Icon(pl.icon, size: size, color: c),
      ),
    );
  }

  // أيقونة المنصة + تسميتها الموحدة في سطر واحد (للشبكة والمضغوط).
  // النص مقيّد بعرض أقصى ويُقصّ بـ ellipsis بدل أن يفيض أو يمتد.
  Widget _platformInline(String raw, bool isDark,
      {double iconSize = 14, double fontSize = 11.5}) {
    final pl = _platformOf(raw);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _platformIcon(pl, iconSize, isDark),
        const SizedBox(width: 5),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 140),
          child: Text(
            pl.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              color: AppColors.classicText(isDark),
            ),
          ),
        ),
      ],
    );
  }

  Color _getStatusColor(String? status) {
    final isDark = ThemeService().isDarkMode;
    switch (status) {
      case 'جديد':
        return AppColors.classicInfo(isDark);
      case 'تم التواصل':
        return AppColors.classicWarning(isDark);
      case 'تم الإسناد':
        return isDark ? AppPalette.purple200 : AppStatus.editPending;
      case 'محول':
        return AppColors.classicSuccess(isDark);
      case 'مرفوض':
        return AppColors.classicError(isDark);
      default:
        return AppColors.classicText2(isDark);
    }
  }

  IconData _getStatusIcon(String? status) {
    switch (status) {
      case 'جديد':
        return Icons.fiber_new_rounded;
      case 'تم التواصل':
        return Icons.phone_callback;
      case 'تم الإسناد':
        return Icons.assignment_ind;
      case 'محول':
        return Icons.check_circle;
      case 'مرفوض':
        return Icons.cancel;
      default:
        return Icons.help_outline;
    }
  }

  // ══════════════════════════════════════════════
  // BUILD — تصميم معتمد 2026-12-21 (صورة أحمد):
  // هيدر كحلي مدمج بالملخص، بحث حبة بيضاء، شرائح فلاتر،
  // كروت منظمة بشبكة موسومة وصف إجراءات مسمّى.
  // ══════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService().isDarkMode;

    return Scaffold(
      drawer: buildAppDrawer(currentRoute: 'frm_MyLeads'),
      backgroundColor: AppColors.classicBg(isDark),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _fetchLeads,
          color: AppColors.gold,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: StaggeredReveal(
                  index: 0,
                  child: _buildHeader(isDark),
                ),
              ),
              SliverToBoxAdapter(
                child: StaggeredReveal(
                  index: 1,
                  child: _buildFilterSection(isDark),
                ),
              ),
              SliverToBoxAdapter(child: _buildResultsBar(isDark)),
              if (_isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppLoading(),
                )
              else if (_loadError)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppEmpty(
                    icon: Icons.cloud_off_rounded,
                    message: 'تعذر تحميل العملاء المحتملين',
                    hint: 'تحقق من الاتصال ثم حاول مرة أخرى.',
                    onRefresh: _fetchLeads,
                    refreshLabel: 'إعادة المحاولة',
                  ),
                )
              else if (_leads.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(isDark),
                )
              else if (_viewMode == 'grid')
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverGrid(
                    gridDelegate:
                        SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      // ارتفاع أدمج من قبل (الكارت امتلأ بمعلومات أكثر)
                      // ويكبر مع مقياس خط الإعدادات حتى لا يفيض المحتوى
                      mainAxisExtent: 320 +
                          ((MediaQuery.textScalerOf(context).scale(1) - 1)
                                  .clamp(0.0, 0.5) *
                              200),
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => StaggeredReveal(
                        index: index + 2,
                        child: _buildLeadGridCard(_leads[index], isDark),
                      ),
                      childCount: _leads.length,
                    ),
                  ),
                )
              else if (_viewMode == 'compact')
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => StaggeredReveal(
                        index: index + 2,
                        child: _buildLeadCompactRow(_leads[index], isDark),
                      ),
                      childCount: _leads.length,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => StaggeredReveal(
                        index: index + 2,
                        child: _buildLeadCard(_leads[index], isDark),
                      ),
                      childCount: _leads.length,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── الهيدر الكحلي المدمج: عنوان + إجمالي + بلاطات حالة ──
  Widget _buildHeader(bool isDark) {
    final topPad = MediaQuery.of(context).padding.top;
    final statusItems =
        _statuses.where((s) => s['label'] != 'الكل').toList();
    return Container(
      padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppDrawerMenuButton(),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _screenTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Container(
                      width: 34,
                      height: 3,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    if (_isMyLeads)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          _perms.fullName?.isNotEmpty == true
                              ? 'المسندة إليك — ${_perms.fullName}'
                              : 'Leads المسندة لك للمتابعة اليومية',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_isMyLeads)
                _headerCircleButton(
                  icon: Icons.list_alt_rounded,
                  tooltip: 'كل الـ Leads',
                  onTap: () {
                    AppHaptics.tap();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LeadsScreen(
                          userId: widget.userId,
                          username: widget.username,
                          myLeadsOnly: false,
                          title: 'كل الـ Leads',
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(width: 8),
              if (_isLoading)
                const SizedBox(
                  width: 42,
                  height: 42,
                  child: Padding(
                    padding: EdgeInsets.all(11),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.goldLight,
                    ),
                  ),
                )
              else
                _headerCircleButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'تحديث',
                  onTap: () {
                    AppHaptics.tap();
                    _fetchLeads();
                  },
                ),
              const SizedBox(width: 8),
              _headerCircleButton(
                icon: Icons.person_add_alt_1_rounded,
                tooltip: 'إضافة Lead يدوي',
                onTap: () {
                  AppHaptics.tap();
                  _openAddLead();
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          // الإجمالي — قابل للضغط (كل الحالات)
          GestureDetector(
            onTap: () {
              AppHaptics.selection();
              setState(() => _selectedStatus = 'الكل');
              _fetchLeads();
            },
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.65),
                      width: 1.4,
                    ),
                    color: AppColors.gold.withValues(alpha: 0.12),
                  ),
                  child: const Icon(
                    Icons.people_alt_rounded,
                    color: AppColors.goldLight,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 1.4,
                  height: 46,
                  color: AppColors.gold.withValues(alpha: 0.55),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'إجمالي العملاء',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          '${_kpiCount('الكل')}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_selectedStatus == 'الكل')
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Text(
                      'الكل',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // بلاطات الحالة الخمس — هي فلتر الحالة نفسه، بلا تكرار
          Row(
            children: [
              for (var i = 0; i < statusItems.length; i++) ...[
                if (i > 0) const SizedBox(width: 7),
                Expanded(child: _buildStatusTile(statusItems[i])),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerCircleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
            color: Colors.white.withValues(alpha: 0.06),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }

  Widget _buildStatusTile(Map<String, dynamic> item) {
    final label = item['label'] as String;
    final color = item['color'] as Color;
    final count = _kpiCount(label);
    final isSelected = _selectedStatus == label;
    return GestureDetector(
      onTap: () {
        AppHaptics.selection();
        setState(() => _selectedStatus = isSelected ? 'الكل' : label);
        _fetchLeads();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.gold.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? AppColors.gold
                : Colors.white.withValues(alpha: 0.14),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    // سطح كحلي دائمًا: درجة ليلية حتى في الوضع الفاتح
                    color: _leadInk(color, true),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.white70,
                        fontSize: 11,
                        fontWeight:
                            isSelected ? FontWeight.w900 : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$count',
                style: TextStyle(
                  color: isSelected ? AppColors.goldLight : Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════
  // FILTER SECTION — بحث حبة بيضاء + ترتيب/فلاتر + شرائح
  // ══════════════════════════════════════════════
  Widget _buildFilterSection(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.classicCard(isDark),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.classicBorder(isDark),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.06),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) {
                      setState(() {});
                      _onSearchChanged();
                    },
                    onSubmitted: (_) => _fetchLeads(),
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.classicText(isDark),
                    ),
                    decoration: InputDecoration(
                      hintText: 'ابحث بالاسم أو رقم الهاتف...',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.classicHint(isDark),
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: AppColors.classicGold(isDark),
                        size: 21,
                      ),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.classicText2(isDark),
                              ),
                              onPressed: () {
                                AppHaptics.selection();
                                _searchController.clear();
                                setState(() {});
                                _fetchLeads();
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 15,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildActionIcon(
                icon: Icons.tune_rounded,
                isDark: isDark,
                badge: _hasActiveFilters,
                onTap: () {
                  AppHaptics.tap();
                  _showAdvancedFilters(isDark);
                },
              ),
              const SizedBox(width: 8),
              _buildActionIcon(
                icon: Icons.swap_vert_rounded,
                isDark: isDark,
                onTap: () {
                  AppHaptics.tap();
                  _showSortSheet(isDark);
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildDropdownFilterChip(
                  isDark: isDark,
                  icon: Icons.calendar_today_rounded,
                  label: _dateFilter == 'مخصص' && _customDateRange != null
                      ? '${_customDateRange!.start.day}/${_customDateRange!.start.month} - ${_customDateRange!.end.day}/${_customDateRange!.end.month}'
                      : _dateFilter == 'الكل'
                          ? 'الفترة'
                          : _dateFilter,
                  active: _dateFilter != 'الكل',
                  filled: true,
                  onTap: () => _showDateSheet(isDark),
                ),
                const SizedBox(width: 7),
                _buildDropdownFilterChip(
                  isDark: isDark,
                  icon: Icons.location_on_outlined,
                  label: _selectedCity == 'الكل'
                      ? 'المدينة'
                      : 'المدينة: $_selectedCity',
                  active: _selectedCity != 'الكل',
                  onTap: () => _pickStringFilter(
                    title: 'المدينة',
                    options: ['الكل', ..._cities],
                    current: _selectedCity,
                    onSelected: (v) {
                      setState(() => _selectedCity = v);
                      _fetchLeads();
                    },
                  ),
                ),
                const SizedBox(width: 7),
                _buildDropdownFilterChip(
                  isDark: isDark,
                  icon: Icons.apartment_rounded,
                  label: _selectedProjectType == 'الكل'
                      ? 'نوع المشروع'
                      : 'نوع المشروع: $_selectedProjectType',
                  active: _selectedProjectType != 'الكل',
                  onTap: () => _pickStringFilter(
                    title: 'نوع المشروع',
                    options: ['الكل', ..._projectTypes],
                    current: _selectedProjectType,
                    onSelected: (v) {
                      setState(() => _selectedProjectType = v);
                      _fetchLeads();
                    },
                  ),
                ),
                if (_canPickEmployee) ...[
                  const SizedBox(width: 7),
                  _buildDropdownFilterChip(
                    isDark: isDark,
                    icon: Icons.badge_outlined,
                    label: _selectedEmployeeId == null
                        ? 'الموظف'
                        : _selectedEmployeeLabel,
                    active: _selectedEmployeeId != null,
                    onTap: () => _pickEmployeeFilter(isDark),
                  ),
                ] else if (_isMyLeads) ...[
                  const SizedBox(width: 7),
                  _buildDropdownFilterChip(
                    isDark: isDark,
                    icon: Icons.assignment_ind_rounded,
                    label: 'مسنَدة لي',
                    active: true,
                    onTap: () {},
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),
          Row(
            children: [
              Text('طريقة العرض',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: AppColors.classicText2(isDark))),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.classicCard(isDark),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _viewToggleBtn('cards', Icons.view_agenda_rounded, 'كروت', isDark),
                  _viewToggleBtn('grid', Icons.grid_view_rounded, 'شبكة', isDark),
                  _viewToggleBtn('compact', Icons.view_list_rounded, 'مضغوط', isDark),
                ]),
              ),
            ],
          ),
          if (_isMyLeads && _perms.employeeId == null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.classicWarning(isDark)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.classicWarning(isDark)
                        .withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  'حسابك غير مربوط بموظف (employeeID). تواصل مع الإدارة لربط المستخدم بموظف حتى تظهر My Leads.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark
                        ? AppColors.warningLight
                        : AppColors.goldDark,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ورقة اختيار الفترة — نفس خيارات الفلاتر الحالية
  void _showDateSheet(bool isDark) {
    AppHaptics.tap();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(24),
          ),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(ctx).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.classicBorder(isDark),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Text(
              'الفترة الزمنية',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: AppColors.classicText(isDark),
              ),
            ),
            const SizedBox(height: 14),
            ..._dateFilters.map(
              (df) {
                final label = df['label'] as String;
                final icon = df['icon'] as IconData;
                final selected = _dateFilter == label;
                return ListTile(
                  leading: Icon(
                    icon,
                    color: selected
                        ? AppColors.classicGold(isDark)
                        : AppColors.classicText2(isDark),
                    size: 20,
                  ),
                  title: Text(
                    label,
                    style: TextStyle(
                      fontWeight:
                          selected ? FontWeight.w900 : FontWeight.w600,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                  trailing: selected
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.classicGold(isDark),
                          size: 20,
                        )
                      : null,
                  onTap: () {
                    AppHaptics.selection();
                    Navigator.pop(ctx);
                    if (label == 'مخصص') {
                      _pickCustomDateRange();
                    } else {
                      setState(() {
                        _dateFilter = label;
                        _customDateRange = null;
                      });
                      _fetchLeads();
                    }
                  },
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _viewToggleBtn(String mode, IconData icon, String label, bool isDark) {
    final sel = _viewMode == mode;
    return GestureDetector(
      onTap: () {
        AppHaptics.selection();
        setState(() => _viewMode = mode);
        _persistFilters();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: sel
              ? (isDark
                  ? AppColors.gold.withValues(alpha: 0.22)
                  : AppColors.navy)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: sel ? AppColors.goldLight : AppColors.classicText2(isDark)),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: sel ? (isDark ? AppColors.goldLight : Colors.white) : AppColors.classicText2(isDark))),
        ]),
      ),
    );
  }

  Widget _buildDropdownFilterChip({
    required bool isDark,
    required IconData icon,
    required String label,
    required bool active,
    bool filled = false,
    required VoidCallback onTap,
  }) {
    final navyFill = filled && active;
    return GestureDetector(
      onTap: () {
        AppHaptics.selection();
        onTap();
      },
      child: Container(
        constraints: const BoxConstraints(maxWidth: 210),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: navyFill
              ? AppColors.navy
              : active
                  ? AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.14)
                  : AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: navyFill
                ? (isDark
                    ? AppColors.gold.withValues(alpha: 0.45)
                    : AppColors.navy)
                : active
                    ? AppColors.gold
                    : AppColors.classicBorder(isDark),
            width: active ? 1.3 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: navyFill
                  ? AppColors.goldLight
                  : AppColors.classicGold(isDark),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                  color: navyFill
                      ? Colors.white
                      : AppColors.classicText(isDark),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: navyFill
                  ? Colors.white70
                  : AppColors.classicText2(isDark),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickStringFilter({
    required String title,
    required List<String> options,
    required String current,
    required ValueChanged<String> onSelected,
  }) async {
    final isDark = ThemeService().isDarkMode;
    var query = '';
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filtered = options
              .where((o) =>
                  query.trim().isEmpty ||
                  o.toLowerCase().contains(query.trim().toLowerCase()))
              .toList();
          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.72,
              ),
              decoration: BoxDecoration(
                color: AppColors.classicCard(isDark),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.classicBorder(isDark),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: TextField(
                      autofocus: false,
                      onChanged: (v) => setSheetState(() => query = v),
                      style: TextStyle(
                          fontSize: 13.5,
                          color: AppColors.classicText(isDark)),
                      decoration: InputDecoration(
                        hintText: 'ابحث في $title...',
                        hintStyle: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.classicHint(isDark)),
                        prefixIcon: Icon(Icons.search_rounded,
                            size: 20, color: AppColors.classicGold(isDark)),
                        filled: true,
                        fillColor: AppColors.classicBg(isDark),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                              color: AppColors.classicBorder(isDark)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                              color: AppColors.classicBorder(isDark)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: AppColors.gold, width: 1.4),
                        ),
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  Flexible(
                    child: filtered.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text('لا توجد نتائج مطابقة',
                                style: TextStyle(
                                    color: AppColors.classicHint(isDark),
                                    fontWeight: FontWeight.w700)),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final v = filtered[i];
                              final sel = v == current;
                              return ListTile(
                                leading: Icon(
                                  sel
                                      ? Icons.check_circle_rounded
                                      : Icons.circle_outlined,
                                  size: 20,
                                  color: sel
                                      ? AppColors.classicGold(isDark)
                                      : AppColors.classicHint(isDark),
                                ),
                                title: Text(
                                  v,
                                  style: TextStyle(
                                    fontWeight: sel
                                        ? FontWeight.w900
                                        : FontWeight.w600,
                                    color: AppColors.classicText(isDark),
                                  ),
                                ),
                                tileColor: sel
                                    ? AppColors.gold
                                        .withValues(alpha: isDark ? 0.16 : 0.10)
                                    : null,
                                onTap: () {
                                  AppHaptics.selection();
                                  Navigator.pop(ctx);
                                  onSelected(v);
                                },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _pickEmployeeFilter(bool isDark) async {
    if (!_canPickEmployee) return;
    if (_employees.isEmpty) await _loadEmployees();
    if (!mounted) return;
    var query = '';
    final searchCtrl = TextEditingController();
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = query.trim().toLowerCase();
          final filtered = _employees.where((e) {
            final m = e as Map;
            return q.isEmpty ||
                '${m['FullName'] ?? ''}'.toLowerCase().contains(q) ||
                '${m['Department'] ?? ''}'.toLowerCase().contains(q);
          }).toList();
          final showAll = q.isEmpty || 'كل الموظفين'.contains(q);
          Widget empTile({
            required String title,
            String? subtitle,
            required bool selected,
            required VoidCallback onTap,
          }) =>
              ListTile(
                leading: Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  size: 21,
                  color: selected
                      ? AppColors.classicGold(isDark)
                      : AppColors.classicHint(isDark),
                ),
                title: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                    color: AppColors.classicText(isDark),
                  ),
                ),
                subtitle: subtitle == null || subtitle.isEmpty
                    ? null
                    : Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11,
                            color: AppColors.classicHint(isDark)),
                      ),
                tileColor: selected
                    ? AppColors.gold.withValues(alpha: isDark ? 0.16 : 0.10)
                    : null,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                onTap: () {
                  AppHaptics.selection();
                  onTap();
                },
              );
          return Padding(
            padding:
                EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.72,
              ),
              decoration: BoxDecoration(
                color: AppColors.classicCard(isDark),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.classicBorder(isDark),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: Text(
                      'فلتر بالموظف',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: TextField(
                      controller: searchCtrl,
                      onChanged: (v) => setSheetState(() => query = v),
                      scrollPadding: const EdgeInsets.only(bottom: 120),
                      style: TextStyle(
                          fontSize: 13.5,
                          color: AppColors.classicText(isDark)),
                      decoration: InputDecoration(
                        hintText: 'ابحث في الموظفين...',
                        hintStyle: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.classicHint(isDark)),
                        prefixIcon: Icon(Icons.search_rounded,
                            size: 20, color: AppColors.classicGold(isDark)),
                        suffixIcon: query.isNotEmpty
                            ? IconButton(
                                icon: Icon(Icons.close_rounded,
                                    size: 18,
                                    color: AppColors.classicText2(isDark)),
                                onPressed: () => setSheetState(() {
                                  query = '';
                                  searchCtrl.clear();
                                }),
                              )
                            : null,
                        filled: true,
                        fillColor: AppColors.classicBg(isDark),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                              color: AppColors.classicBorder(isDark)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                              color: AppColors.classicBorder(isDark)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                              color: AppColors.gold, width: 1.4),
                        ),
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  Flexible(
                    child: (!showAll && filtered.isEmpty)
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.search_off_rounded,
                                    size: 30,
                                    color: AppColors.classicHint(isDark)),
                                const SizedBox(height: 8),
                                Text('لا توجد نتائج مطابقة لبحثك',
                                    style: TextStyle(
                                        color: AppColors.classicHint(isDark),
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                            children: [
                              if (showAll)
                                empTile(
                                  title: 'كل الموظفين',
                                  selected: _selectedEmployeeId == null,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    setState(() => _selectedEmployeeId = null);
                                    _fetchLeads();
                                  },
                                ),
                              ...filtered.map((e) {
                                final m = e as Map;
                                final id = m['EmployeeId'] ?? m['EmployeeID'];
                                final idInt =
                                    id is int ? id : int.tryParse('$id');
                                final sel =
                                    idInt != null && idInt == _selectedEmployeeId;
                                return empTile(
                                  title: '${m['FullName'] ?? ''}',
                                  subtitle: m['Department']?.toString(),
                                  selected: sel,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    setState(() => _selectedEmployeeId = idInt);
                                    _fetchLeads();
                                  },
                                );
                              }),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    searchCtrl.dispose();
  }

  Widget _buildActionIcon({
    required IconData icon,
    required bool isDark,
    bool badge = false,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: badge && _activeFilterCount > 0
                    ? AppColors.gold
                    : AppColors.classicBorder(isDark),
              ),
            ),
            child: Icon(
              icon,
              color: AppColors.classicText(isDark),
              size: 22,
            ),
          ),
          if (badge && _activeFilterCount > 0)
            PositionedDirectional(
              top: -4,
              end: -4,
              child: Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  color: AppColors.gold,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '$_activeFilterCount',
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── شريط النتائج: شرائح الفلاتر النشطة فقط عند وجودها ──
  Widget _buildResultsBar(bool isDark) {
    if (!_hasActiveFilters) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (_selectedStatus != 'الكل')
              _buildActiveFilterChip(
                label: _selectedStatus,
                color: _getStatusColor(_selectedStatus),
                isDark: isDark,
                onRemove: () {
                  setState(() => _selectedStatus = 'الكل');
                  _fetchLeads();
                },
              ),
            if (_dateFilter != 'الكل')
              _buildActiveFilterChip(
                label: _dateFilter == 'مخصص' && _customDateRange != null
                    ? '${_customDateRange!.start.day}/${_customDateRange!.start.month} - ${_customDateRange!.end.day}/${_customDateRange!.end.month}'
                    : _dateFilter,
                color: AppColors.info,
                isDark: isDark,
                onRemove: () {
                  setState(() {
                    _dateFilter = 'الكل';
                    _customDateRange = null;
                  });
                  _fetchLeads();
                },
              ),
            if (_selectedCity != 'الكل')
              _buildActiveFilterChip(
                label: _selectedCity,
                color: AppColors.info,
                isDark: isDark,
                onRemove: () {
                  setState(() => _selectedCity = 'الكل');
                  _fetchLeads();
                },
              ),
            if (_selectedProjectType != 'الكل')
              _buildActiveFilterChip(
                label: _selectedProjectType,
                color: AppStatus.editPending,
                isDark: isDark,
                onRemove: () {
                  setState(() => _selectedProjectType = 'الكل');
                  _fetchLeads();
                },
              ),
            if (_canPickEmployee && _selectedEmployeeId != null)
              _buildActiveFilterChip(
                label: _selectedEmployeeLabel,
                color: AppStatus.profit,
                isDark: isDark,
                onRemove: () {
                  setState(() => _selectedEmployeeId = null);
                  _fetchLeads();
                },
              ),
            if (_isMyLeads)
              _buildActiveFilterChip(
                label: 'مسنَدة لي',
                color: AppStatus.editPending,
                isDark: isDark,
                onRemove: () {},
              ),
            if (_searchController.text.trim().isNotEmpty)
              _buildActiveFilterChip(
                label: '"${_searchController.text.trim()}"',
                color: AppColors.neutral,
                isDark: isDark,
                onRemove: () {
                  _searchController.clear();
                  setState(() {});
                  _fetchLeads();
                },
              ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () {
                AppHaptics.selection();
                _clearAllFilters();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.classicError(isDark).withValues(
                    alpha: isDark ? 0.18 : 0.08,
                  ),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: AppColors.classicError(isDark)
                        .withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.restart_alt_rounded,
                      size: 13,
                      color: AppColors.classicError(isDark),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'مسح الكل',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.classicError(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveFilterChip({
    required String label,
    required Color color,
    required bool isDark,
    required VoidCallback onRemove,
  }) {
    final ink = _leadInk(color, isDark);
    return Container(
      margin: const EdgeInsetsDirectional.only(end: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: ink.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () {
              AppHaptics.selection();
              onRemove();
            },
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.close_rounded, size: 10, color: ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return AppEmpty(
      icon: Icons.search_off_rounded,
      message: 'لا توجد نتائج مطابقة',
      hint: 'جرّب تغيير كلمات البحث أو إعادة تعيين الفلاتر.',
      onRefresh: _hasActiveFilters ? _clearAllFilters : null,
      refreshLabel: 'مسح الفلاتر',
    );
  }

  // ══════════════════════════════════════════════
  // LEAD CARD — كارت منظم: شبكة موسومة + إجراءات مسمّاة
  // ══════════════════════════════════════════════

  /// تاريخ الليد بصيغة عربية مقروءة في سطر واحد
  /// (مثال: 21 ديسمبر 2026 • 1:49 ص) بدل الصيغة الخام من الخادم.
  String _fmtLeadDate(dynamic v) {
    if (v == null || '$v'.trim().isEmpty) return '';
    final raw = '$v'.trim();
    DateTime? dt = DateTime.tryParse(raw);
    if (dt == null) {
      for (final pattern in const [
        'M/d/yyyy h:mm:ss a',
        'M/d/yyyy h:mm a',
        'yyyy/MM/dd HH:mm:ss',
        'yyyy/MM/dd HH:mm',
        'd/M/yyyy HH:mm',
        'yyyy-MM-dd',
      ]) {
        try {
          dt = DateFormat(pattern).parseStrict(raw);
          break;
        } catch (_) {}
      }
    }
    if (dt == null) return raw;
    final local = dt.toLocal();
    const months = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
    ];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'ص' : 'م';
    return '${local.day} ${months[local.month - 1]} ${local.year} • $hour12:$minute $period';
  }

  Widget _buildLeadCard(dynamic lead, bool isDark) {
    final status = '${lead['LeadStatus'] ?? 'جديد'}';
    final statusColor = _getStatusColor(status);
    final name = '${lead['FullName'] ?? 'بدون اسم'}';
    final phone = '${lead['Phone'] ?? ''}';
    final phone2 = '${lead['Phone2'] ?? ''}';
    final date = _fmtLeadDate(lead['LeadDate'] ?? lead['CreatedAt']);
    final campaign =
        '${lead['CampaignName'] ?? lead['AdName'] ?? 'إعلان عام'}';
    final assigned =
        '${lead['AssignedEmployeeName'] ?? lead['EmployeeName'] ?? 'غير مسند'}';

    String v(dynamic x) => '${x ?? ''}'.trim();

    // خلايا الشبكة بترتيب الصورة، والفارغة مخفية
    final cells = <(IconData, String, String, bool)>[
      if (phone.isNotEmpty)
        (
          Icons.phone_iphone_rounded,
          'الهاتف',
          phone2.isNotEmpty ? '$phone\n$phone2' : phone,
          true,
        ),
      if (v(lead['City']).isNotEmpty)
        (Icons.location_on_outlined, 'المدينة', v(lead['City']), false),
      if (v(lead['ProjectType']).isNotEmpty)
        (Icons.apartment_rounded, 'نوع المشروع', v(lead['ProjectType']), false),
      (Icons.campaign_outlined, 'الحملة', campaign, false),
      if (v(lead['Platform']).isNotEmpty)
        (Icons.public_rounded, 'المنصة', _platformOf(v(lead['Platform'])).label, false),
      (Icons.person_outline_rounded, 'المسؤول', assigned, false),
      if (v(lead['BestTimeToReach']).isNotEmpty)
        (
          Icons.access_time_rounded,
          'أفضل وقت للاتصال',
          v(lead['BestTimeToReach']),
          false,
        ),
      if (v(lead['Budget']).isNotEmpty)
        (Icons.account_balance_wallet_outlined, 'الميزانية', v(lead['Budget']), false),
    ];

    final canManage = _canEditLead &&
        status != LeadsService.statusConverted &&
        status != LeadsService.statusRejected;
    final canConvert = canManage &&
        LeadsService.canConvert(Map<String, dynamic>.from(lead as Map));

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: () => _openDetail(lead),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.classicCard(isDark),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.classicBorder(isDark)),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // شريط الحالة على حافة البداية
                  Container(width: 4, color: statusColor),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  color: AppColors.navy,
                                  borderRadius: BorderRadius.circular(14),
                                  border: isDark
                                      ? Border.all(
                                          color: AppColors.gold
                                              .withValues(alpha: 0.45))
                                      : null,
                                ),
                                child: Center(
                                  child: Text(
                                    name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : '?',
                                    style: const TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.goldLight,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    // الاسم وحده بلا شريحة منصة تزحمه —
                                    // المنصة في خليتها بشبكة المعلومات تحت
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.classicText(isDark),
                                      ),
                                    ),
                                    if (date.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.schedule_rounded,
                                            size: 13,
                                            color:
                                                AppColors.classicHint(isDark),
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              date,
                                              maxLines: 1,
                                              overflow:
                                                  TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.classicHint(
                                                  isDark,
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
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(
                                    alpha: isDark ? 0.18 : 0.10,
                                  ),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: statusColor.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: statusColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      status,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w900,
                                        color: statusColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Divider(
                            height: 1,
                            color: AppColors.classicBorder(isDark),
                          ),
                          const SizedBox(height: 12),
                          _buildInfoGrid(cells, isDark),
                          const SizedBox(height: 13),
                          Row(
                            children: [
                              if (phone.isNotEmpty) ...[
                                _leadAction(
                                  icon: Icons.call_rounded,
                                  label: 'اتصال',
                                  color: AppColors.classicSuccess(isDark),
                                  isDark: isDark,
                                  onTap: () => _launchTel(phone),
                                ),
                                const SizedBox(width: 6),
                                _leadAction(
                                  icon: Icons.chat_rounded,
                                  faIcon: FontAwesomeIcons.whatsapp,
                                  label: 'واتساب',
                                  color: AppColors.classicSuccess(isDark),
                                  isDark: isDark,
                                  onTap: () => _launchWa(phone),
                                ),
                                const SizedBox(width: 6),
                              ],
                              if (canManage) ...[
                                _leadAction(
                                  icon: Icons.person_add_alt_1_rounded,
                                  label: 'إسناد',
                                  color: AppColors.classicInfo(isDark),
                                  isDark: isDark,
                                  onTap: () => _quickAssign(lead),
                                ),
                                const SizedBox(width: 6),
                                if (canConvert) ...[
                                  _leadAction(
                                    icon: Icons.swap_horiz_rounded,
                                    label: 'تحويل',
                                    color: AppColors.classicWarning(isDark),
                                    isDark: isDark,
                                    onTap: () => _quickConvert(lead),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                _leadAction(
                                  icon: Icons.block_rounded,
                                  label: _perms.canRejectLeadDirectly
                                      ? 'رفض'
                                      : 'طلب رفض',
                                  color: AppColors.classicError(isDark),
                                  isDark: isDark,
                                  onTap: () => _quickReject(lead),
                                ),
                                const SizedBox(width: 6),
                              ],
                              _leadAction(
                                icon: Icons.visibility_outlined,
                                label: 'التفاصيل',
                                color: Colors.white,
                                isDark: isDark,
                                filled: true,
                                onTap: () => _openDetail(lead),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }


  // ── عرض الشبكة ──
  // كارت ممتلئ بمعلومات الليد الحقيقية (الفارغ مخفي) وبلا فراغ ميت:
  // هاتف، مدينة، مشروع، حملة، منصة بأيقونتها، مسؤول، أفضل وقت،
  // ميزانية، تاريخ. المنصة ليست شريحة بجوار الاسم بل سطر في المعلومات.
  Widget _buildLeadGridCard(dynamic lead, bool isDark) {
    final status = '${lead['LeadStatus'] ?? 'جديد'}';
    final statusColor = _getStatusColor(status);
    final name = '${lead['FullName'] ?? 'بدون اسم'}';
    final phone = '${lead['Phone'] ?? ''}';
    String v(dynamic x) => '${x ?? ''}'.trim();
    final campaign = v(lead['CampaignName']).isNotEmpty
        ? v(lead['CampaignName'])
        : v(lead['AdName']);
    final assigned = v(lead['AssignedEmployeeName']).isNotEmpty
        ? v(lead['AssignedEmployeeName'])
        : v(lead['EmployeeName']);
    final date = _fmtLeadDate(lead['LeadDate'] ?? lead['CreatedAt']);
    final pl =
        v(lead['Platform']).isNotEmpty ? _platformOf(v(lead['Platform'])) : null;

    Widget line(IconData icon, String text,
            {bool ltr = false, FaIconData? fa, Color? iconColor}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            if (fa != null)
              SizedBox(
                width: 15,
                height: 15,
                child: Center(
                  child: FaIcon(fa,
                      size: 13.5,
                      color: iconColor ?? AppColors.classicText2(isDark)),
                ),
              )
            else
              Icon(icon,
                  size: 15,
                  color: iconColor ?? AppColors.classicText2(isDark)),
            const SizedBox(width: 5),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Directionality(
                  textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
                  child: Text(text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11.5,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: AppColors.classicText(isDark))),
                ),
              ),
            ),
          ]),
        );

    return GestureDetector(
      onTap: () => _openDetail(lead),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.classicBorder(isDark)),
          boxShadow: [
            BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.06),
                blurRadius: 14,
                offset: const Offset(0, 5)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 4, color: statusColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                                color: AppColors.navy,
                                borderRadius: BorderRadius.circular(11),
                                border: isDark
                                    ? Border.all(
                                        color: AppColors.gold
                                            .withValues(alpha: 0.45))
                                    : null),
                            child: Center(
                              child: Text(
                                  name.isNotEmpty
                                      ? name[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.goldLight)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 13.5,
                                        height: 1.2,
                                        fontWeight: FontWeight.w900,
                                        color:
                                            AppColors.classicText(isDark))),
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(
                                        alpha: isDark ? 0.18 : 0.10),
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                        color: statusColor.withValues(
                                            alpha: 0.45)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                            color: statusColor,
                                            shape: BoxShape.circle),
                                      ),
                                      const SizedBox(width: 4),
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                            maxWidth: 110),
                                        child: Text(status,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w900,
                                                color: statusColor)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Divider(
                          height: 1, color: AppColors.classicBorder(isDark)),
                      const SizedBox(height: 8),
                      if (phone.isNotEmpty)
                        line(Icons.phone_iphone_rounded, phone, ltr: true),
                      if (v(lead['City']).isNotEmpty)
                        line(Icons.location_on_outlined, v(lead['City'])),
                      if (v(lead['ProjectType']).isNotEmpty)
                        line(Icons.apartment_rounded, v(lead['ProjectType'])),
                      if (campaign.isNotEmpty)
                        line(Icons.campaign_outlined, 'الحملة: $campaign'),
                      if (pl != null)
                        line(pl.icon, pl.label,
                            fa: pl.fa, iconColor: _platformColor(pl, isDark)),
                      line(Icons.person_outline_rounded,
                          'المسؤول: ${assigned.isNotEmpty ? assigned : 'غير مسند'}'),
                      if (v(lead['BestTimeToReach']).isNotEmpty)
                        line(Icons.access_time_rounded,
                            'أفضل وقت: ${v(lead['BestTimeToReach'])}'),
                      if (v(lead['Budget']).isNotEmpty)
                        line(Icons.account_balance_wallet_outlined,
                            'الميزانية: ${v(lead['Budget'])}'),
                      if (date.isNotEmpty)
                        line(Icons.schedule_rounded, date),
                      const Spacer(),
                      const SizedBox(height: 6),
                      Row(children: [
                        if (phone.isNotEmpty) ...[
                          _leadAction(
                            icon: Icons.call_rounded,
                            label: 'اتصال',
                            color: AppColors.classicSuccess(isDark),
                            isDark: isDark,
                            onTap: () => _launchTel(phone),
                          ),
                          const SizedBox(width: 6),
                          _leadAction(
                            icon: Icons.chat_rounded,
                            faIcon: FontAwesomeIcons.whatsapp,
                            label: 'واتساب',
                            color: AppColors.classicSuccess(isDark),
                            isDark: isDark,
                            onTap: () => _launchWa(phone),
                          ),
                          const SizedBox(width: 6),
                        ],
                        _leadAction(
                          icon: Icons.visibility_outlined,
                          label: 'التفاصيل',
                          color: Colors.white,
                          isDark: isDark,
                          filled: true,
                          onTap: () => _openDetail(lead),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── العرض المضغوط ──
  // صف نظيف المحاذاة: اسم + حالة موسومة، هاتف LTR، مدينة/مشروع،
  // ثم منصة بأيقونة صغيرة + مسؤول (أو تاريخ عند غيابه).
  // المنصة ليست بجوار الاسم حتى لا تزحمه، والإجراءات كما هي.
  Widget _buildLeadCompactRow(dynamic lead, bool isDark) {
    final status = '${lead['LeadStatus'] ?? 'جديد'}';
    final statusColor = _getStatusColor(status);
    final name = '${lead['FullName'] ?? 'بدون اسم'}';
    final phone = '${lead['Phone'] ?? ''}';
    String v(dynamic x) => '${x ?? ''}'.trim();
    final sub = [
      if (v(lead['City']).isNotEmpty) v(lead['City']),
      if (v(lead['ProjectType']).isNotEmpty) v(lead['ProjectType']),
    ].join(' • ');
    final assigned = v(lead['AssignedEmployeeName']).isNotEmpty
        ? v(lead['AssignedEmployeeName'])
        : v(lead['EmployeeName']);
    final date = _fmtLeadDate(lead['LeadDate'] ?? lead['CreatedAt']);
    final hasPlatform = v(lead['Platform']).isNotEmpty;
    final tail = assigned.isNotEmpty ? assigned : date;
    Widget iconBtn(Widget icon, VoidCallback onTap) => GestureDetector(
          onTap: () {
            AppHaptics.tap();
            onTap();
          },
          child: Container(
            width: 37,
            height: 37,
            decoration: BoxDecoration(
              color: AppColors.classicBg(isDark),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Center(child: icon),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: () => _openDetail(lead),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.classicCard(isDark),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(12),
                    border: isDark
                        ? Border.all(
                            color:
                                AppColors.gold.withValues(alpha: 0.45))
                        : null),
                child: Center(
                  child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: AppColors.goldLight)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w900,
                                color: AppColors.classicText(isDark))),
                      ),
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(
                              alpha: isDark ? 0.18 : 0.10),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                              color: statusColor.withValues(alpha: 0.45)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                                color: statusColor, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 4),
                          Text(status,
                              maxLines: 1,
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  color: statusColor)),
                        ]),
                      ),
                    ]),
                    if (phone.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(children: [
                        Icon(Icons.phone_iphone_rounded,
                            size: 13, color: AppColors.classicText2(isDark)),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(phone,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.classicText2(isDark))),
                            ),
                          ),
                        ),
                      ]),
                    ],
                    if (sub.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.classicHint(isDark))),
                    ],
                    if (hasPlatform || tail.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Row(children: [
                        if (hasPlatform)
                          Flexible(
                            child: _platformInline(v(lead['Platform']), isDark,
                                iconSize: 13, fontSize: 11),
                          ),
                        if (hasPlatform && tail.isNotEmpty)
                          Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 6),
                            child: Text('•',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.classicHint(isDark))),
                          ),
                        if (tail.isNotEmpty)
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                    assigned.isNotEmpty
                                        ? Icons.person_outline_rounded
                                        : Icons.schedule_rounded,
                                    size: 13,
                                    color: AppColors.classicText2(isDark)),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(tail,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color:
                                              AppColors.classicText2(isDark))),
                                ),
                              ],
                            ),
                          ),
                      ]),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (phone.isNotEmpty) ...[
                iconBtn(
                    Icon(Icons.call_rounded,
                        size: 18, color: AppColors.classicSuccess(isDark)),
                    () => _launchTel(phone)),
                const SizedBox(width: 6),
                iconBtn(
                    FaIcon(FontAwesomeIcons.whatsapp,
                        size: 18, color: AppColors.classicSuccess(isDark)),
                    () => _launchWa(phone)),
                const SizedBox(width: 6),
              ],
              iconBtn(
                  Icon(Icons.chevron_left_rounded,
                      size: 20, color: AppColors.classicGold(isDark)),
                  () => _openDetail(lead)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoGrid(
    List<(IconData, String, String, bool)> cells,
    bool isDark,
  ) {
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 2) {
      final pair = cells.skip(i).take(2).toList();
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _infoCell(pair[0], isDark)),
              if (pair.length == 2) ...[
                VerticalDivider(
                  width: 22,
                  thickness: 1,
                  color: AppColors.classicBorder(isDark),
                ),
                Expanded(child: _infoCell(pair[1], isDark)),
              ] else
                const Spacer(),
            ],
          ),
        ),
      );
      if (i + 2 < cells.length) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Divider(
              height: 1,
              color: AppColors.classicBorder(isDark),
            ),
          ),
        );
      }
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
  }

  Widget _infoCell((IconData, String, String, bool) cell, bool isDark) {
    final (icon, label, value, ltr) = cell;
    // خلية المنصة تأخذ أيقونة المنصة نفسها (قيمتها تسمية موحدة أصلًا
    // من _platformOf) بدل الأيقونة العامة، وبنفس مقاس بقية الأيقونات
    final pl = label == 'المنصة' ? _platformOf(value) : null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pl != null)
          _platformIcon(pl, 19, isDark)
        else
          Icon(
            icon,
            size: 19,
            color: AppColors.classicText2(isDark),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.classicHint(isDark),
                ),
              ),
              const SizedBox(height: 2),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Directionality(
                  textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
                  child: Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _leadAction({
    required IconData icon,
    FaIconData? faIcon,
    required String label,
    required Color color,
    required bool isDark,
    bool filled = false,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
          decoration: BoxDecoration(
            color: filled
                ? AppColors.navy
                : color.withValues(alpha: isDark ? 0.16 : 0.10),
            borderRadius: BorderRadius.circular(13),
            border: filled && isDark
                ? Border.all(
                    color: AppColors.gold.withValues(alpha: 0.45))
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (faIcon != null)
                FaIcon(faIcon, size: 19, color: color)
              else
                Icon(icon, size: 19, color: color),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════
  // SORT BOTTOM SHEET
  // ══════════════════════════════════════════════
  void _showSortSheet(bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Theme.of(ctx).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.xxxl),
          ),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(ctx).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Text(
              'ترتيب النتائج',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Theme.of(ctx).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 14),
            ..._sortOptions.map(
              (option) => ListTile(
                leading: Icon(
                  _sortBy == option
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: _sortBy == option
                      ? AppColors.classicInfo(isDark)
                      : Theme.of(ctx).colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                title: Text(
                  option,
                  style: TextStyle(
                    fontWeight: _sortBy == option
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: Theme.of(ctx).colorScheme.onSurface,
                  ),
                ),
                onTap: () {
                  AppHaptics.selection();
                  setState(() {
                    _sortBy = option;
                    _sortLeads();
                  });
                  Navigator.pop(ctx);
                },
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════
  // ADVANCED FILTERS
  // ══════════════════════════════════════════════
  void _showAdvancedFilters(bool isDark) {
    String tempStatus = _selectedStatus;
    String tempSort = _sortBy;
    String tempDate = _dateFilter;
    String tempCity = _selectedCity;
    String tempProject = _selectedProjectType;
    int? tempSourceId = _selectedSourceId;
    int? tempAdTypeId = _selectedAdTypeId;
    int? tempEmp = _selectedEmployeeId;

    // بحث نصي داخل القوائم الطويلة — يفلتر الشرائح لحظيًا فقط،
    // ولا يغيّر أي قيمة فلتر أو منطق تطبيق
    var qCity = '';
    var qProject = '';
    var qSource = '';
    var qCampaign = '';
    var qEmp = '';
    final qCityCtrl = TextEditingController();
    final qProjectCtrl = TextEditingController();
    final qSourceCtrl = TextEditingController();
    final qCampaignCtrl = TextEditingController();
    final qEmpCtrl = TextEditingController();

    bool matches(String label, String q) =>
        q.trim().isEmpty ||
        label.toLowerCase().contains(q.trim().toLowerCase());

    String sourceLabel(int? id) {
      if (id == null) return '';
      for (final src in _sources) {
        if ((src['SourceID'] as num?)?.toInt() == id) {
          return (src['SourceNameAr'] ?? src['SourceName'] ?? '').toString();
        }
      }
      return '';
    }

    String campaignLabel(int? id) {
      if (id == null) return '';
      for (final a in _adTypes) {
        if ((a['AdTypeID'] as num?)?.toInt() == id) {
          return (a['AdTypeNameAr'] ?? a['AdTypeName'] ?? '').toString();
        }
      }
      return '';
    }

    String empLabel(int? id) {
      if (id == null) return '';
      for (final e in _employees) {
        final m = e as Map;
        final raw = m['EmployeeId'] ?? m['EmployeeID'];
        final idInt = raw is int ? raw : int.tryParse('$raw');
        if (idInt == id) return '${m['FullName'] ?? ''}';
      }
      return '';
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          // ── قسم منظم: بطاقة بعنوان وأيقونة وملخص الاختيار الحالي ──
          Widget section({
            required IconData icon,
            required String title,
            String trailing = '',
            required Widget child,
          }) =>
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.classicCard(isDark),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.navy.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: AppColors.gold
                                .withValues(alpha: isDark ? 0.18 : 0.14),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(icon,
                              size: 17,
                              color: AppColors.classicGold(isDark)),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.classicText(isDark),
                            ),
                          ),
                        ),
                        if (trailing.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 130),
                            child: Text(
                              trailing,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                color: AppColors.classicGold(isDark),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    child,
                  ],
                ),
              );

          // ── حقل بحث داخل قائمة طويلة ──
          Widget searchField({
            required String hint,
            required TextEditingController controller,
            required ValueChanged<String> onChanged,
          }) =>
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: controller,
                  onChanged: onChanged,
                  scrollPadding: const EdgeInsets.only(bottom: 160),
                  style: TextStyle(
                      fontSize: 13.5, color: AppColors.classicText(isDark)),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.classicHint(isDark)),
                    prefixIcon: Icon(Icons.search_rounded,
                        size: 20, color: AppColors.classicGold(isDark)),
                    suffixIcon: controller.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.close_rounded,
                                size: 18,
                                color: AppColors.classicText2(isDark)),
                            onPressed: () {
                              controller.clear();
                              onChanged('');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: AppColors.classicBg(isDark),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: AppColors.classicBorder(isDark)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: AppColors.classicBorder(isDark)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          const BorderSide(color: AppColors.gold, width: 1.4),
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              );

          Widget emptySearch() => Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.search_off_rounded,
                        size: 19, color: AppColors.classicHint(isDark)),
                    const SizedBox(width: 7),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 240),
                      child: Text(
                        'لا توجد نتائج مطابقة لبحثك',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.classicHint(isDark),
                        ),
                      ),
                    ),
                  ],
                ),
              );

          // ── شريحة اختيار: المختار كحلي/ذهبي بعلامة صح واضحة ──
          Widget choiceChip({
            required String label,
            required bool selected,
            IconData? icon,
            Color? dotColor,
            required VoidCallback onTap,
          }) {
            final selBg = isDark ? AppColors.gold : AppColors.navy;
            final selFg = isDark ? AppColors.navy : Colors.white;
            return GestureDetector(
              onTap: () {
                AppHaptics.selection();
                onTap();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                constraints: const BoxConstraints(maxWidth: 280),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? selBg : AppColors.classicBg(isDark),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? (isDark ? AppColors.gold : AppColors.navy)
                        : AppColors.classicBorder(isDark),
                    width: selected ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected)
                      Icon(Icons.check_rounded,
                          size: 15,
                          color: isDark
                              ? AppColors.navy
                              : AppColors.goldLight)
                    else if (icon != null)
                      Icon(icon,
                          size: 15, color: AppColors.classicGold(isDark)),
                    if (selected || icon != null) const SizedBox(width: 6),
                    if (dotColor != null) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            color: dotColor, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                    ],
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              selected ? FontWeight.w900 : FontWeight.w700,
                          color: selected
                              ? selFg
                              : AppColors.classicText(isDark),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          Widget chipsWrap(List<Widget> chips) => chips.isEmpty
              ? emptySearch()
              : Wrap(spacing: 8, runSpacing: 8, children: chips);

          // القوائم بعد بحثها النصي (القيم نفسها بلا أي تغيير)
          final cityOptions = ['الكل', ..._cities]
              .where((c) => matches(c, qCity))
              .toList();
          final projectOptions = ['الكل', ..._projectTypes]
              .where((c) => matches(c, qProject))
              .toList();
          final sourceOptions = _sources
              .where((src) => matches(
                  (src['SourceNameAr'] ?? src['SourceName'] ?? '').toString(),
                  qSource))
              .toList();
          final campaignOptions = _adTypes
              .where((a) => matches(
                  (a['AdTypeNameAr'] ?? a['AdTypeName'] ?? '').toString(),
                  qCampaign))
              .toList();
          final empOptions = _employees.where((e) {
            final m = e as Map;
            return matches('${m['FullName'] ?? ''}', qEmp);
          }).toList();

          final tempActiveCount = (tempStatus != 'الكل' ? 1 : 0) +
              (tempDate != 'الكل' ? 1 : 0) +
              (tempCity != 'الكل' ? 1 : 0) +
              (tempProject != 'الكل' ? 1 : 0) +
              (tempSourceId != null ? 1 : 0) +
              (tempAdTypeId != null ? 1 : 0) +
              (_canPickEmployee && tempEmp != null ? 1 : 0);

          return DraggableScrollableSheet(
            initialChildSize: 0.78,
            maxChildSize: 0.92,
            minChildSize: 0.45,
            builder: (ctx, scrollController) => Container(
              decoration: BoxDecoration(
                color: AppColors.classicBg(isDark),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
                child: Column(
                  children: [
                    // ── ترويسة كحلية بهوية كوكوبولو ──
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: AppGradients.identityHeader,
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'الفلاتر المتقدمة',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    Container(
                                      width: 34,
                                      height: 3,
                                      margin: const EdgeInsets.only(top: 5),
                                      decoration: BoxDecoration(
                                        color: AppColors.gold,
                                        borderRadius:
                                            BorderRadius.circular(99),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      tempActiveCount == 0
                                          ? 'لا فلاتر مختارة — كل النتائج ظاهرة'
                                          : 'مختار حاليًا: $tempActiveCount فلتر',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              GestureDetector(
                                onTap: () {
                                  AppHaptics.tap();
                                  Navigator.pop(ctx);
                                },
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.35)),
                                    color:
                                        Colors.white.withValues(alpha: 0.06),
                                  ),
                                  child: const Icon(Icons.close_rounded,
                                      color: Colors.white, size: 19),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        children: [
                          section(
                            icon: Icons.flag_outlined,
                            title: 'الحالة',
                            trailing: tempStatus == 'الكل' ? '' : tempStatus,
                            child: chipsWrap(_statuses.map((st) {
                              final label = st['label'] as String;
                              return choiceChip(
                                label: label,
                                selected: tempStatus == label,
                                dotColor: st['color'] as Color,
                                onTap: () =>
                                    setSheetState(() => tempStatus = label),
                              );
                            }).toList()),
                          ),
                          const SizedBox(height: 12),
                          section(
                            icon: Icons.location_on_outlined,
                            title: 'المدينة',
                            trailing: tempCity == 'الكل' ? '' : tempCity,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_cities.length >= 7)
                                  searchField(
                                    hint: 'ابحث في المدن...',
                                    controller: qCityCtrl,
                                    onChanged: (v) =>
                                        setSheetState(() => qCity = v),
                                  ),
                                chipsWrap(cityOptions
                                    .map((c) => choiceChip(
                                          label: c,
                                          selected: tempCity == c,
                                          icon: Icons.location_city_rounded,
                                          onTap: () => setSheetState(
                                              () => tempCity = c),
                                        ))
                                    .toList()),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          section(
                            icon: Icons.apartment_rounded,
                            title: 'نوع المشروع',
                            trailing:
                                tempProject == 'الكل' ? '' : tempProject,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_projectTypes.length >= 7)
                                  searchField(
                                    hint: 'ابحث في أنواع المشاريع...',
                                    controller: qProjectCtrl,
                                    onChanged: (v) =>
                                        setSheetState(() => qProject = v),
                                  ),
                                chipsWrap(projectOptions
                                    .map((c) => choiceChip(
                                          label: c,
                                          selected: tempProject == c,
                                          icon: Icons.category_rounded,
                                          onTap: () => setSheetState(
                                              () => tempProject = c),
                                        ))
                                    .toList()),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          section(
                            icon: Icons.contact_phone_outlined,
                            title: 'المصدر',
                            trailing: sourceLabel(tempSourceId),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_sources.length >= 7)
                                  searchField(
                                    hint: 'ابحث في المصادر...',
                                    controller: qSourceCtrl,
                                    onChanged: (v) =>
                                        setSheetState(() => qSource = v),
                                  ),
                                chipsWrap([
                                  if (matches('كل المصادر', qSource))
                                    choiceChip(
                                      label: 'كل المصادر',
                                      selected: tempSourceId == null,
                                      icon: Icons.all_inclusive_rounded,
                                      onTap: () => setSheetState(
                                          () => tempSourceId = null),
                                    ),
                                  ...sourceOptions.map((src) {
                                    final label = (src['SourceNameAr'] ??
                                            src['SourceName'] ??
                                            '')
                                        .toString();
                                    return choiceChip(
                                      label: label,
                                      selected: tempSourceId ==
                                          (src['SourceID'] as num?)?.toInt(),
                                      icon: Icons.contact_phone_rounded,
                                      onTap: () => setSheetState(() =>
                                          tempSourceId =
                                              (src['SourceID'] as num?)
                                                  ?.toInt()),
                                    );
                                  }),
                                ]),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          section(
                            icon: Icons.campaign_outlined,
                            title: 'الحملة الإعلانية',
                            trailing: campaignLabel(tempAdTypeId),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_adTypes.length >= 7)
                                  searchField(
                                    hint: 'ابحث في الحملات...',
                                    controller: qCampaignCtrl,
                                    onChanged: (v) =>
                                        setSheetState(() => qCampaign = v),
                                  ),
                                chipsWrap([
                                  if (matches('كل الحملات', qCampaign))
                                    choiceChip(
                                      label: 'كل الحملات',
                                      selected: tempAdTypeId == null,
                                      icon: Icons.all_inclusive_rounded,
                                      onTap: () => setSheetState(
                                          () => tempAdTypeId = null),
                                    ),
                                  ...campaignOptions.map((a) {
                                    final label = (a['AdTypeNameAr'] ??
                                            a['AdTypeName'] ??
                                            '')
                                        .toString();
                                    return choiceChip(
                                      label: label,
                                      selected: tempAdTypeId ==
                                          (a['AdTypeID'] as num?)?.toInt(),
                                      icon: Icons.campaign_rounded,
                                      onTap: () => setSheetState(() =>
                                          tempAdTypeId =
                                              (a['AdTypeID'] as num?)
                                                  ?.toInt()),
                                    );
                                  }),
                                ]),
                              ],
                            ),
                          ),
                          if (_canPickEmployee) ...[
                            const SizedBox(height: 12),
                            section(
                              icon: Icons.badge_outlined,
                              title: 'الموظف',
                              trailing: empLabel(tempEmp),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_employees.length >= 7)
                                    searchField(
                                      hint: 'ابحث في الموظفين...',
                                      controller: qEmpCtrl,
                                      onChanged: (v) =>
                                          setSheetState(() => qEmp = v),
                                    ),
                                  chipsWrap([
                                    if (matches('كل الموظفين', qEmp))
                                      choiceChip(
                                        label: 'كل الموظفين',
                                        selected: tempEmp == null,
                                        icon: Icons.groups_rounded,
                                        onTap: () => setSheetState(
                                            () => tempEmp = null),
                                      ),
                                    ...empOptions.map((e) {
                                      final m = e as Map;
                                      final id =
                                          m['EmployeeId'] ?? m['EmployeeID'];
                                      final idInt = id is int
                                          ? id
                                          : int.tryParse('$id');
                                      return choiceChip(
                                        label: '${m['FullName'] ?? ''}',
                                        selected:
                                            tempEmp != null && tempEmp == idInt,
                                        icon: Icons.person_rounded,
                                        onTap: () => setSheetState(
                                            () => tempEmp = idInt),
                                      );
                                    }),
                                  ]),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          section(
                            icon: Icons.calendar_today_outlined,
                            title: 'الفترة الزمنية',
                            trailing: tempDate == 'الكل' ? '' : tempDate,
                            child: chipsWrap(_dateFilters.map((df) {
                              final label = df['label'] as String;
                              return choiceChip(
                                label: label,
                                selected: tempDate == label,
                                icon: df['icon'] as IconData,
                                onTap: () {
                                  if (label == 'مخصص') {
                                    Navigator.pop(ctx);
                                    _pickCustomDateRange();
                                  } else {
                                    setSheetState(() => tempDate = label);
                                  }
                                },
                              );
                            }).toList()),
                          ),
                          const SizedBox(height: 12),
                          section(
                            icon: Icons.swap_vert_rounded,
                            title: 'ترتيب',
                            trailing: tempSort == 'الأحدث' ? '' : tempSort,
                            child: chipsWrap(_sortOptions
                                .map((option) => choiceChip(
                                      label: option,
                                      selected: tempSort == option,
                                      icon: Icons.sort_rounded,
                                      onTap: () => setSheetState(
                                          () => tempSort = option),
                                    ))
                                .toList()),
                          ),
                        ],
                      ),
                    ),
                    // ── أزرار واضحة: مسح الكل + تطبيق، فوق الكيبورد ──
                    Container(
                      padding: EdgeInsets.fromLTRB(16, 12, 16,
                          14 + MediaQuery.of(ctx).viewInsets.bottom),
                      decoration: BoxDecoration(
                        color: AppColors.classicCard(isDark),
                        border: Border(
                          top: BorderSide(
                              color: AppColors.classicBorder(isDark)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                AppHaptics.tap();
                                setSheetState(() {
                                  tempStatus = 'الكل';
                                  tempSort = 'الأحدث';
                                  tempDate = 'الكل';
                                  tempCity = 'الكل';
                                  tempProject = 'الكل';
                                  tempSourceId = null;
                                  tempAdTypeId = null;
                                  tempEmp = null;
                                  qCity = '';
                                  qProject = '';
                                  qSource = '';
                                  qCampaign = '';
                                  qEmp = '';
                                  qCityCtrl.clear();
                                  qProjectCtrl.clear();
                                  qSourceCtrl.clear();
                                  qCampaignCtrl.clear();
                                  qEmpCtrl.clear();
                                });
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                    AppColors.classicError(isDark),
                                side: BorderSide(
                                    color: AppColors.classicError(isDark)
                                        .withValues(alpha: 0.55)),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.restart_alt_rounded,
                                  size: 18),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'مسح الكل',
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                AppHaptics.tap();
                                setState(() {
                                  _selectedStatus = tempStatus;
                                  _sortBy = tempSort;
                                  _dateFilter = tempDate;
                                  _selectedCity = tempCity;
                                  _selectedProjectType = tempProject;
                                  _selectedSourceId = tempSourceId;
                                  _selectedAdTypeId = tempAdTypeId;
                                  _selectedEmployeeId = _canPickEmployee
                                      ? tempEmp
                                      : (_isMyLeads
                                          ? _perms.employeeId
                                          : tempEmp);
                                  if (tempDate != 'مخصص') {
                                    _customDateRange = null;
                                  }
                                });
                                _fetchLeads();
                                Navigator.pop(ctx);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.navy,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: Icon(Icons.check_rounded,
                                  size: 18, color: AppColors.goldLight),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'تطبيق الفلاتر',
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900),
                                ),
                              ),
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
        },
      ),
    ).then((_) {
      qCityCtrl.dispose();
      qProjectCtrl.dispose();
      qSourceCtrl.dispose();
      qCampaignCtrl.dispose();
      qEmpCtrl.dispose();
    });
  }
}
