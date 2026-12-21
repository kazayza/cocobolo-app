import 'package:flutter/material.dart';

import '../widgets/app_snackbar.dart';

import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import '../services/app_colors.dart';
import '../services/theme_service.dart';
import '../services/leads_service.dart';
import '../services/opportunities_service.dart';
import '../services/permission_service.dart';
import 'opportunity_details_screen.dart';
import '../widgets/design_kit.dart';
import '../services/design_tokens.dart';
import '../services/app_haptics.dart';
import '../features/home/widgets/staggered_reveal.dart';

/// Lead details — Blazor LeadDetailsV2 workflow parity
class LeadDetailScreen extends StatefulWidget {
  final int leadId;
  final int userId;
  final String username;

  const LeadDetailScreen({
    super.key,
    required this.leadId,
    required this.userId,
    required this.username,
  });

  @override
  State<LeadDetailScreen> createState() => _LeadDetailScreenState();
}

class _LeadDetailScreenState extends State<LeadDetailScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _lead;
  // تم إلغاء طلب المدير من الليدز - الرفض مباشر بدون GM
  // Map<String, dynamic>? _pendingReject; // ملغي
  List<dynamic> _interactions = [];
  List<dynamic> _employees = [];
  List<dynamic> _sources = [];
  List<dynamic> _categories = [];
  List<dynamic> _taskTypes = [];
  List<dynamic> _adTypes = [];
  final _oppService = OpportunitiesService();

  final _perms = PermissionService();
  bool get _canEdit =>
      _perms.canEdit('frm_LeadsCRM') ||
      _perms.isAdmin ||
      _perms.isSalesManager ||
      _perms.isSales ||
      _perms.isGeneralManager;

  bool get _isDark => ThemeService().isDarkMode;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        LeadsService.getLeadById(widget.leadId),
        LeadsService.getInteractions(widget.leadId),
        LeadsService.getEmployees(),
        _sources.isEmpty ? _oppService.getSources() : Future.value(_sources),
        _categories.isEmpty
            ? _oppService.getCategories()
            : Future.value(_categories),
        _taskTypes.isEmpty
            ? _oppService.getTaskTypes()
            : Future.value(_taskTypes),
        _adTypes.isEmpty ? _oppService.getAdTypes() : Future.value(_adTypes),
      ]);
      if (!mounted) return;
      setState(() {
        _lead = results[0] as Map<String, dynamic>?;
        _interactions = results[1] as List<dynamic>;
        _employees = results[2] as List<dynamic>;
        _sources = List<dynamic>.from(results[3] as List? ?? const []);
        _categories = List<dynamic>.from(results[4] as List? ?? const []);
        _taskTypes = List<dynamic>.from(results[5] as List? ?? const []);
        _adTypes = List<dynamic>.from(results[6] as List? ?? const []);
        _loading = false;
        if (_lead == null) _error = 'الـ Lead غير موجود';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'فشل تحميل البيانات';
      });
    }
  }

  String get _status => '${_lead?['LeadStatus'] ?? LeadsService.statusNew}';
  bool get _locked => LeadsService.isLocked(_lead);
  bool get _canConvert => _canEdit && LeadsService.canConvert(_lead);

  Color _statusColor(String s) {
    switch (s) {
      case LeadsService.statusNew:
        return AppColors.classicInfo(_isDark);
      case LeadsService.statusAssigned:
        return _isDark ? AppPalette.purple200 : AppStatus.editPending;
      case LeadsService.statusContacted:
        return AppColors.classicWarning(_isDark);
      case LeadsService.statusConverted:
        return AppColors.classicSuccess(_isDark);
      case LeadsService.statusRejected:
        return AppColors.classicError(_isDark);
      default:
        return AppColors.classicText2(_isDark);
    }
  }

  IconData _statusIcon(String s) {
    switch (s) {
      case LeadsService.statusNew:
        return Icons.fiber_new_rounded;
      case LeadsService.statusAssigned:
        return Icons.assignment_ind_rounded;
      case LeadsService.statusContacted:
        return Icons.phone_callback_rounded;
      case LeadsService.statusConverted:
        return Icons.check_circle_rounded;
      case LeadsService.statusRejected:
        return Icons.cancel_rounded;
      default:
        return Icons.circle;
    }
  }

  Future<void> _launchTel(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _launchWhatsApp(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    var p = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (p.startsWith('00')) p = p.substring(2);
    if (p.startsWith('0')) p = '20${p.substring(1)}';
    final uri = Uri.parse('https://wa.me/$p');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _quickStatus(String status, {String? rejectedReason}) async {
    if (_busy || _locked || !_canEdit) return;
    setState(() => _busy = true);
    final res = await LeadsService.updateLead(
      leadId: widget.leadId,
      userName: widget.username,
      leadStatus: status,
      rejectedReason: rejectedReason,
      feedback: status == LeadsService.statusContacted
          ? 'تم التواصل من تطبيق الموبايل'
          : null,
      actorRole: _perms.role,
    );
    setState(() => _busy = false);
    if (!mounted) return;
    final ok = res['success'] == true;
    _toast(
      ok ? (res['message'] ?? 'تم التحديث') : (res['message'] ?? 'فشل'),
      ok: ok,
    );
    if (ok) await _loadAll();
  }

  Future<void> _saveNotes(String notes) async {
    setState(() => _busy = true);
    final res = await LeadsService.updateLead(
      leadId: widget.leadId,
      userName: widget.username,
      notes: notes,
    );
    setState(() => _busy = false);
    if (!mounted) return;
    final ok = res['success'] == true;
    _toast(ok ? 'تم حفظ الملاحظات' : (res['message'] ?? 'فشل الحفظ'), ok: ok);
    if (ok) await _loadAll();
  }

  void _toast(String msg, {bool ok = true}) {
    AppSnackbar.show(
      context,
      msg,
      type: AppSnackbar.typeFor(ok ? AppColors.success : AppColors.error),
      backgroundColor: ok ? AppColors.success : AppColors.error,
    );
  }

  // ═══════════════════════════════════════════════════════════
  // DIALOGS
  // ═══════════════════════════════════════════════════════════
  Future<void> _openInteractionSheet() async {
    if (!_canEdit || _locked) return;
    String type = LeadsService.typeCall;
    String? newStatus;
    final summaryCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final rejectCtrl = TextEditingController();
    DateTime? followUp;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface(_isDark),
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
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.neutralLight,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'تسجيل تواصل',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'نوع التواصل',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: LeadsService.interactionTypes
                          .where((t) => t != LeadsService.typeConverted)
                          .map((t) {
                            final sel = type == t;
                            return ChoiceChip(
                              label: Text(
                                t,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.classicText(_isDark),
                                ),
                              ),
                              selected: sel,
                              onSelected: (_) => setModal(() => type = t),
                              backgroundColor: AppColors.classicInner(_isDark),
                              selectedColor: AppColors.gold.withValues(
                                alpha: 0.35,
                              ),
                              side: BorderSide(
                                color: sel
                                    ? AppColors.classicGold(_isDark)
                                    : AppColors.classicBorder(_isDark),
                              ),
                              showCheckmark: false,
                            );
                          })
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: summaryCtrl,
                      decoration: _inputDeco('ملخص سريع'),
                      style: TextStyle(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      decoration: _inputDeco('تفاصيل / ملاحظات'),
                      style: TextStyle(),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      value: newStatus,
                      isExpanded: true,
                      dropdownColor: AppColors.classicCard(_isDark),
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.classicText(_isDark),
                      ),
                      decoration: _inputDeco('تحديث الحالة (اختياري)'),
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(
                            'تلقائي حسب نوع التواصل',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        DropdownMenuItem(
                          value: LeadsService.statusContacted,
                          child: Text(
                            LeadsService.statusContacted,
                            style: TextStyle(),
                          ),
                        ),
                        DropdownMenuItem(
                          value: LeadsService.statusRejected,
                          child: Text(
                            LeadsService.statusRejected,
                            style: TextStyle(),
                          ),
                        ),
                      ],
                      onChanged: (v) => setModal(() => newStatus = v),
                    ),
                    if (newStatus == LeadsService.statusRejected) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: rejectCtrl,
                        decoration: _inputDeco('سبب الرفض *'),
                        style: TextStyle(),
                      ),
                    ],
                    const SizedBox(height: 10),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event),
                      title: Text(
                        followUp == null
                            ? 'موعد متابعة (اختياري)'
                            : _fmtDate(followUp),
                        style: TextStyle(fontSize: 13),
                      ),
                      trailing: followUp != null
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () => setModal(() => followUp = null),
                            )
                          : null,
                      onTap: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                          initialDate: DateTime.now().add(
                            const Duration(days: 1),
                          ),
                        );
                        if (d == null) return;
                        final t = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay.now(),
                        );
                        setModal(() {
                          followUp = DateTime(
                            d.year,
                            d.month,
                            d.day,
                            t?.hour ?? 10,
                            t?.minute ?? 0,
                          );
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'لو لم تُختر حالة: الاتصال / واتساب / متابعة / ملاحظة يحوّلون الحالة إلى «تم التواصل» تلقائيًا.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary(_isDark),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text('إلغاء', style: TextStyle()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isDark
                                  ? AppColors.darkCard
                                  : AppColors.navy,
                              foregroundColor: Colors.white,
                              side: _isDark
                                  ? BorderSide(
                                      color: AppColors.gold.withValues(
                                        alpha: 0.45,
                                      ),
                                    )
                                  : null,
                            ),
                            onPressed: () {
                              if (newStatus == LeadsService.statusRejected &&
                                  rejectCtrl.text.trim().isEmpty) {
                                return;
                              }
                              Navigator.pop(ctx, true);
                            },
                            child: Text('حفظ', style: TextStyle()),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (saved != true) return;
    setState(() => _busy = true);
    final res = await LeadsService.addInteraction(
      leadId: widget.leadId,
      userName: widget.username,
      interactionType: type,
      summary: summaryCtrl.text.trim().isEmpty ? null : summaryCtrl.text.trim(),
      notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
      newLeadStatus: newStatus,
      rejectedReason: rejectCtrl.text.trim().isEmpty
          ? null
          : rejectCtrl.text.trim(),
      nextFollowUpDate: followUp,
    );
    setState(() => _busy = false);
    if (!mounted) return;
    final ok = res['success'] == true;
    _toast(ok ? (res['message'] ?? 'تم') : (res['message'] ?? 'فشل'), ok: ok);
    if (ok) await _loadAll();
  }

  Future<void> _openAssignSheet() async {
    if (!_canEdit || _locked) return;
    int? selected = _lead?['AssignedEmployeeId'] is int
        ? _lead!['AssignedEmployeeId'] as int
        : int.tryParse('${_lead?['AssignedEmployeeId'] ?? ''}');

    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.surface(_isDark),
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
                    'إسناد الموظف المسؤول',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: (MediaQuery.sizeOf(ctx).height * 0.45).clamp(
                      0.0,
                      320.0,
                    ),
                    child: ListView.builder(
                      itemCount: _employees.length,
                      itemBuilder: (_, i) {
                        final e = _employees[i] as Map;
                        final id = e['EmployeeId'] ?? e['EmployeeID'];
                        final idInt = id is int ? id : int.tryParse('$id');
                        final name = '${e['FullName'] ?? ''}';
                        return RadioListTile<int>(
                          value: idInt ?? -1,
                          groupValue: selected,
                          activeColor: AppColors.classicGold(_isDark),
                          title: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(),
                          ),
                          subtitle: e['Department'] != null
                              ? Text(
                                  '${e['Department']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11),
                                )
                              : null,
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
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isDark
                                ? AppColors.darkCard
                                : AppColors.navy,
                            foregroundColor: Colors.white,
                            side: _isDark
                                ? BorderSide(
                                    color: AppColors.gold.withValues(
                                      alpha: 0.45,
                                    ),
                                  )
                                : null,
                          ),
                          onPressed: selected == null
                              ? null
                              : () => Navigator.pop(ctx, true),
                          child: Text('حفظ الإسناد', style: TextStyle()),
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
    setState(() => _busy = true);
    final res = await LeadsService.updateLead(
      leadId: widget.leadId,
      userName: widget.username,
      assignedEmployeeId: selected,
    );
    setState(() => _busy = false);
    if (!mounted) return;
    final success = res['success'] == true;
    _toast(success ? 'تم الإسناد' : (res['message'] ?? 'فشل'), ok: success);
    if (success) await _loadAll();
  }

  Future<void> _openConvertSheet() async {
    if (!_canConvert) {
      _toast('يجب تسجيل تواصل قبل التحويل', ok: false);
      return;
    }
    // Ensure lookups
    if (_sources.isEmpty || _categories.isEmpty || _taskTypes.isEmpty) {
      setState(() => _busy = true);
      try {
        final looks = await Future.wait([
          _oppService.getSources(),
          _oppService.getCategories(),
          _oppService.getTaskTypes(),
          _oppService.getAdTypes(),
          _employees.isEmpty
              ? LeadsService.getEmployees()
              : Future.value(_employees),
        ]);
        if (!mounted) return;
        setState(() {
          _sources = looks[0] as List<dynamic>;
          _categories = looks[1] as List<dynamic>;
          _taskTypes = looks[2] as List<dynamic>;
          _adTypes = looks[3] as List<dynamic>;
          _employees = looks[4] as List<dynamic>;
          _busy = false;
        });
      } catch (e) {
        setState(() => _busy = false);
        _toast('فشل تحميل قوائم التحويل', ok: false);
        return;
      }
    }

    int? empId = _lead?['AssignedEmployeeId'] is int
        ? _lead!['AssignedEmployeeId'] as int
        : int.tryParse('${_lead?['AssignedEmployeeId'] ?? ''}');
    int? sourceId;
    int? categoryId;
    int? adTypeId;
    int? taskTypeId;
    final valueCtrl = TextEditingController();
    final notesCtrl = TextEditingController(text: '${_lead?['Notes'] ?? ''}');

    int? _idOf(dynamic m, List<String> keys) {
      if (m is! Map) return null;
      for (final k in keys) {
        final v = m[k];
        if (v == null) continue;
        if (v is int) return v;
        final p = int.tryParse('$v');
        if (p != null) return p;
      }
      return null;
    }

    String _nameOf(dynamic m) {
      if (m is! Map) return '';
      return '${m['SourceNameAr'] ?? m['SourceName'] ?? m['CategoryNameAr'] ?? m['CategoryName'] ?? m['AdTypeNameAr'] ?? m['AdTypeName'] ?? m['TaskTypeNameAr'] ?? m['TaskTypeName'] ?? m['nameAr'] ?? m['name'] ?? m['Name'] ?? ''}';
    }

    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface(_isDark),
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
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'تحويل Lead → عميل + فرصة',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'حدد الموظف والمصدر والفئة ونوع المهمة والقيمة المتوقعة',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary(_isDark),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<int>(
                      value: empId,
                      isExpanded: true,
                      dropdownColor: AppColors.classicCard(_isDark),
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.classicText(_isDark),
                      ),
                      decoration: _inputDeco('الموظف المسؤول عن الفرصة *'),
                      items: _employees.map((e) {
                        final m = e as Map;
                        final id = _idOf(m, ['EmployeeId', 'EmployeeID']);
                        return DropdownMenuItem(
                          value: id ?? 0,
                          child: Text(
                            '${m['FullName']}',
                            style: TextStyle(fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (v) => setModal(() => empId = v),
                    ),
                    const SizedBox(height: 10),
                    if (_sources.isNotEmpty)
                      DropdownButtonFormField<int>(
                        value: sourceId,
                        isExpanded: true,
                        dropdownColor: AppColors.classicCard(_isDark),
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.classicText(_isDark),
                        ),
                        decoration: _inputDeco('مصدر التواصل'),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('—')),
                          ..._sources.map((e) {
                            final id = _idOf(e, ['SourceID', 'SourceId', 'id']);
                            return DropdownMenuItem(
                              value: id,
                              child: Text(
                                _nameOf(e),
                                style: TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) => setModal(() => sourceId = v),
                      ),
                    if (_sources.isNotEmpty) const SizedBox(height: 10),
                    if (_categories.isNotEmpty)
                      DropdownButtonFormField<int>(
                        value: categoryId,
                        isExpanded: true,
                        dropdownColor: AppColors.classicCard(_isDark),
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.classicText(_isDark),
                        ),
                        decoration: _inputDeco('فئة الاهتمام'),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('—')),
                          ..._categories.map((e) {
                            final id = _idOf(e, [
                              'CategoryID',
                              'CategoryId',
                              'id',
                            ]);
                            return DropdownMenuItem(
                              value: id,
                              child: Text(
                                _nameOf(e),
                                style: TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) => setModal(() => categoryId = v),
                      ),
                    if (_categories.isNotEmpty) const SizedBox(height: 10),
                    if (_adTypes.isNotEmpty)
                      DropdownButtonFormField<int>(
                        value: adTypeId,
                        isExpanded: true,
                        dropdownColor: AppColors.classicCard(_isDark),
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.classicText(_isDark),
                        ),
                        decoration: _inputDeco('نوع الإعلان'),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('—')),
                          ..._adTypes.map((e) {
                            final id = _idOf(e, ['AdTypeID', 'AdTypeId', 'id']);
                            return DropdownMenuItem(
                              value: id,
                              child: Text(
                                _nameOf(e),
                                style: TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) => setModal(() => adTypeId = v),
                      ),
                    if (_adTypes.isNotEmpty) const SizedBox(height: 10),
                    if (_taskTypes.isNotEmpty)
                      DropdownButtonFormField<int>(
                        value: taskTypeId,
                        isExpanded: true,
                        dropdownColor: AppColors.classicCard(_isDark),
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.classicText(_isDark),
                        ),
                        decoration: _inputDeco('نوع مهمة المتابعة'),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('—')),
                          ..._taskTypes.map((e) {
                            final id = _idOf(e, [
                              'TaskTypeID',
                              'TaskTypeId',
                              'id',
                            ]);
                            return DropdownMenuItem(
                              value: id,
                              child: Text(
                                _nameOf(e),
                                style: TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) => setModal(() => taskTypeId = v),
                      ),
                    if (_taskTypes.isNotEmpty) const SizedBox(height: 10),
                    TextField(
                      controller: valueCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: _inputDeco('القيمة المتوقعة (ج.م)'),
                      style: TextStyle(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      decoration: _inputDeco('ملاحظات'),
                      style: TextStyle(),
                    ),
                    const SizedBox(height: 16),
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
                            child: Text('تأكيد التحويل', style: TextStyle()),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (go != true || empId == null) return;
    setState(() => _busy = true);
    final res = await LeadsService.convertLeadToClient(
      leadId: widget.leadId,
      userName: widget.username,
      employeeId: empId!,
      expectedValue: double.tryParse(valueCtrl.text) ?? 0,
      notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
      sourceId: sourceId,
      categoryId: categoryId,
      adTypeId: adTypeId,
      taskTypeId: taskTypeId,
    );
    setState(() => _busy = false);
    if (!mounted) return;
    final success = res['success'] == true;
    _toast(
      success
          ? (res['message'] ?? 'تم التحويل بنجاح ')
          : (res['message'] ?? 'فشل التحويل'),
      ok: success,
    );
    if (success) {
      await _loadAll();
      final oppId = res['opportunityId'] ?? res['OpportunityId'];
      if (oppId != null && mounted) {
        final id = oppId is int ? oppId : int.tryParse('$oppId');
        if (id != null) {
          final open = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text(
                'تم التحويل',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              content: Text('هل تريد فتح فرصة البيع #$id؟', style: TextStyle()),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: Text('لاحقاً', style: TextStyle()),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: Text('فتح الفرصة', style: TextStyle()),
                ),
              ],
            ),
          );
          if (open == true && mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OpportunityDetailsScreen(
                  opportunityId: id,
                  userId: widget.userId,
                  username: widget.username,
                ),
              ),
            );
          }
        }
      }
    }
  }

  Future<void> _confirmReject() async {
    // تم إلغاء طلب المدير - رفض مباشر للجميع
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.classicError(_isDark).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.block_rounded,
                color: AppColors.classicError(_isDark),
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'رفض الـ Lead مباشر',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.classicText2(_isDark)
                      .withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'سيتم رفض الـ Lead مباشرة بدون إرسال طلب للمدير العام. الخسارة الحقيقية تكون في العملاء الفعليين بعد التحويل.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.classicText2(_isDark),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                decoration: _inputDeco('سبب الرفض *'),
                style: TextStyle(),
                maxLines: 3,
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
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              'رفض مباشر',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final reason = ctrl.text.trim();
    if (reason.isEmpty) {
      _toast('سبب الرفض مطلوب', ok: false);
      return;
    }
    await _quickStatus(LeadsService.statusRejected, rejectedReason: reason);
  }

  Future<void> _editNotes() async {
    final ctrl = TextEditingController(text: '${_lead?['Notes'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('الملاحظات', style: TextStyle(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          style: TextStyle(),
          decoration: _inputDeco('اكتب ملاحظاتك'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text('إلغاء', style: TextStyle()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text('حفظ', style: TextStyle()),
          ),
        ],
      ),
    );
    if (ok == true) await _saveNotes(ctrl.text);
  }

  InputDecoration _inputDeco(String label) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        fontSize: 13,
        color: AppColors.classicText2(_isDark),
      ),
      floatingLabelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.classicGold(_isDark),
      ),
      filled: true,
      fillColor: AppColors.classicInner(_isDark),
      border: border(AppColors.classicBorder(_isDark)),
      enabledBorder: border(AppColors.classicBorder(_isDark)),
      focusedBorder: border(AppColors.classicGold(_isDark), 1.4),
      errorBorder: border(
        AppColors.classicError(_isDark).withValues(alpha: 0.7),
      ),
      focusedErrorBorder: border(AppColors.classicError(_isDark), 1.4),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );
  }

  // ── المنصة: تسمية عربية موحدة + أيقونة احترافية ──
  ({FaIconData? fa, IconData icon, String label, Color color}) _platformOf(
    String raw,
  ) {
    final v = raw.trim().toLowerCase();
    bool has(List<String> ks) => ks.any(v.contains);
    // صيغ مختصرة شائعة — مطابقة تامة بعد trim/lowercase
    if (v == 'fb')
      return (
        fa: FontAwesomeIcons.facebookF,
        icon: Icons.facebook,
        label: 'فيسبوك',
        color: const Color(0xFF1877F2),
      );
    if (v == 'ig' || v == 'insta')
      return (
        fa: FontAwesomeIcons.instagram,
        icon: Icons.camera_alt_rounded,
        label: 'إنستجرام',
        color: const Color(0xFFE1306C),
      );
    if (v == 'wa')
      return (
        fa: FontAwesomeIcons.whatsapp,
        icon: Icons.chat_rounded,
        label: 'واتساب',
        color: const Color(0xFF25D366),
      );
    if (v == 'tt')
      return (
        fa: FontAwesomeIcons.tiktok,
        icon: Icons.music_note_rounded,
        label: 'تيك توك',
        color: const Color(0xFF111111),
      );
    if (v == 'yt')
      return (
        fa: FontAwesomeIcons.youtube,
        icon: Icons.play_circle_rounded,
        label: 'يوتيوب',
        color: const Color(0xFFFF0000),
      );
    if (v == 'tg')
      return (
        fa: FontAwesomeIcons.telegram,
        icon: Icons.send_rounded,
        label: 'تليجرام',
        color: const Color(0xFF229ED9),
      );
    if (has(['facebook', 'فيسبوك', 'فيس بوك', 'meta', 'ميتا']))
      return (
        fa: FontAwesomeIcons.facebookF,
        icon: Icons.facebook,
        label: 'فيسبوك',
        color: const Color(0xFF1877F2),
      );
    if (has(['whatsapp', 'واتساب', 'واتس']))
      return (
        fa: FontAwesomeIcons.whatsapp,
        icon: Icons.chat_rounded,
        label: 'واتساب',
        color: const Color(0xFF25D366),
      );
    if (has(['instagram', 'انستجرام', 'إنستجرام', 'انستا']))
      return (
        fa: FontAwesomeIcons.instagram,
        icon: Icons.camera_alt_rounded,
        label: 'إنستجرام',
        color: const Color(0xFFE1306C),
      );
    if (has(['tiktok', 'تيك توك', 'تيكتوك']))
      return (
        fa: FontAwesomeIcons.tiktok,
        icon: Icons.music_note_rounded,
        label: 'تيك توك',
        color: const Color(0xFF111111),
      );
    if (has(['google', 'جوجل', 'قوقل']))
      return (
        fa: FontAwesomeIcons.google,
        icon: Icons.search_rounded,
        label: 'جوجل',
        color: const Color(0xFF4285F4),
      );
    if (has(['snapchat', 'سناب']))
      return (
        fa: FontAwesomeIcons.snapchat,
        icon: Icons.camera_rounded,
        label: 'سناب شات',
        color: const Color(0xFFB7A600),
      );
    if (has(['telegram', 'تليجرام', 'تلغرام']))
      return (
        fa: FontAwesomeIcons.telegram,
        icon: Icons.send_rounded,
        label: 'تليجرام',
        color: const Color(0xFF229ED9),
      );
    if (has(['youtube', 'يوتيوب']))
      return (
        fa: FontAwesomeIcons.youtube,
        icon: Icons.play_circle_rounded,
        label: 'يوتيوب',
        color: const Color(0xFFFF0000),
      );
    if (has(['twitter', 'تويتر']) || v == 'x')
      return (
        fa: FontAwesomeIcons.xTwitter,
        icon: Icons.alternate_email_rounded,
        label: 'إكس',
        color: const Color(0xFF111111),
      );
    if (has(['website', 'web', 'موقع', 'الموقع']))
      return (
        fa: FontAwesomeIcons.globe,
        icon: Icons.language_rounded,
        label: 'الموقع الإلكتروني',
        color: AppColors.goldLight,
      );
    if (has(['manual', 'يدوي', 'يدوى']))
      return (
        fa: null,
        icon: Icons.edit_note_rounded,
        label: 'إدخال يدوي',
        color: AppColors.goldLight,
      );
    if (has(['phone', 'call', 'اتصال', 'هاتف', 'مكالمة']))
      return (
        fa: null,
        icon: Icons.call_rounded,
        label: 'اتصال هاتفي',
        color: AppColors.goldLight,
      );
    return (
      fa: null,
      icon: Icons.public_rounded,
      label: raw.trim(),
      color: AppColors.goldLight,
    );
  }

  Widget _platformChip(String raw) {
    final pl = _platformOf(raw);
    // ألوان العلامات الداكنة (تيك توك/إكس) لا تُقرأ على الكحلي — تُعرض بالكريمي
    final fg = pl.color == const Color(0xFF111111)
        ? const Color(0xFFF1EDE2)
        : pl.color;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width - 32,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: fg.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: fg.withValues(alpha: 0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pl.fa != null)
              FaIcon(pl.fa, size: 14, color: fg)
            else
              Icon(pl.icon, size: 14, color: fg),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                pl.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.classicBg(_isDark),
        body: _loading
            ? const AppLoading()
            : _error != null
            ? AppError(message: _error!, onRetry: _loadAll)
            : Stack(
                children: [
                  RefreshIndicator(
                    onRefresh: _loadAll,
                    color: AppColors.gold,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(0, 0, 0, 100),
                      children: [
                        StaggeredReveal(index: 0, child: _buildHeaderCard()),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_canEdit && !_locked) _buildActionsRow(),
                              if (_canEdit && !_locked)
                                const SizedBox(height: 12),
                              // تم إلغاء بانر طلب المدير - الرفض مباشر الآن
                              _buildSection(
                                'بيانات العميل',
                                Icons.person_rounded,
                                [
                                  _info('الاسم', _lead!['FullName']),
                                  _info('الهاتف', _lead!['Phone'], ltr: true),
                                  if (_lead!['Phone2'] != null)
                                    _info(
                                      'هاتف 2',
                                      _lead!['Phone2'],
                                      ltr: true,
                                    ),
                                  if (_lead!['Email'] != null)
                                    _info('البريد', _lead!['Email'], ltr: true),
                                  if (_lead!['City'] != null)
                                    _info('المدينة', _lead!['City']),
                                  if (_lead!['Area'] != null)
                                    _info('المنطقة', _lead!['Area']),
                                  if (_lead!['Address'] != null)
                                    _info('العنوان', _lead!['Address']),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _buildSection(
                                'الحملة والإعلان',
                                Icons.campaign_rounded,
                                [
                                  _info(
                                    'المنصة',
                                    _lead!['Platform'] == null
                                        ? null
                                        : _platformOf('${_lead!['Platform']}')
                                              .label,
                                  ),
                                  _info('الحملة', _lead!['CampaignName']),
                                  _info('الإعلان', _lead!['AdName']),
                                  _info('المجموعة', _lead!['AdSetName']),
                                  _info('الفورم', _lead!['FormName']),
                                  _info('نوع المشروع', _lead!['ProjectType']),
                                  _info(
                                    'مرحلة المشروع',
                                    _lead!['ProjectStage'],
                                  ),
                                  _info('الميزانية', _lead!['Budget']),
                                  _info('متخذ القرار', _lead!['DecisionMaker']),
                                  _info('أفضل وقت', _lead!['BestTimeToReach']),
                                ],
                              ),
                              const SizedBox(height: 12),
                              StaggeredReveal(
                                index: 1,
                                child: _buildAssignmentCard(),
                              ),
                              const SizedBox(height: 12),
                              StaggeredReveal(
                                index: 2,
                                child: _buildNotesCard(),
                              ),
                              const SizedBox(height: 12),
                              if (_lead!['IsConverted'] == true ||
                                  _lead!['IsConverted'] == 1)
                                _buildConvertedLinks(),
                              if (_lead!['IsConverted'] == true ||
                                  _lead!['IsConverted'] == 1)
                                const SizedBox(height: 12),
                              StaggeredReveal(
                                index: 3,
                                child: _buildTimeline(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_busy)
                    Container(
                      color: Colors.black26,
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.classicGold(_isDark),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _buildHeaderCard() {
    final s = _status;
    final color = _statusColor(s);
    final name = '${_lead?['FullName'] ?? ''}';
    final initials = name.trim().isEmpty
        ? '?'
        : name.trim().substring(0, 1).toUpperCase();
    final phone = '${_lead?['Phone'] ?? ''}';
    final platform = '${_lead?['Platform'] ?? ''}'.trim();
    final city = '${_lead?['City'] ?? ''}'.trim();
    final budget = '${_lead?['Budget'] ?? ''}'.trim();
    final lastContact = '${_lead?['LastContactDate'] ?? ''}'.trim();
    final topPad = MediaQuery.of(context).padding.top;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: AppGradients.identityHeader,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── الشريط العلوي: رجوع / العنوان / تحديث ──
            Row(
              children: [
                GestureDetector(
                  onTap: () {
                    AppHaptics.tap();
                    Navigator.pop(context);
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      size: 20,
                      color: Color(0xFFF1EDE2),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'تفاصيل العميل المحتمل',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: Color(0xFFF1EDE2),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: _busy
                      ? null
                      : () {
                          AppHaptics.tap();
                          _loadAll();
                        },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Icon(
                      Icons.refresh_rounded,
                      size: 20,
                      color: AppColors.goldLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // ── الهوية: صورة / اسم (الأكبر) / رقم ذهبي LTR / شارات ──
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.gold, width: 2.5),
                  ),
                  child: Center(
                    child: Text(
                      initials,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          height: 1.25,
                        ),
                      ),
                      if (phone.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              phone,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.4,
                                color: AppColors.goldLight,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      // الحالة + المنصة + رقم الليد في صف شارات واحد هادئ
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge(
                            label: s,
                            color: color,
                            icon: _statusIcon(s),
                            filled: true,
                          ),
                          if (platform.isNotEmpty) _platformChip(platform),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                            ),
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                '#${_lead!['LeadId']}',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w800,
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
            const SizedBox(height: 16),
            Divider(
              height: 1,
              thickness: 1,
              color: AppColors.gold.withValues(alpha: 0.28),
            ),
            const SizedBox(height: 14),
            // ── إجراءات الاتصال: ثلاث خانات متساوية بعرض الهيدر كله ──
            Row(
              children: [
                Expanded(
                  child: _quickActionBtn(
                    Icons.call_rounded,
                    'اتصال',
                    AppColors.infoLight,
                    () => _launchTel(phone),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _faQuickActionBtn(
                    FontAwesomeIcons.whatsapp,
                    'واتساب',
                    AppColors.whatsapp,
                    () => _launchWhatsApp(phone),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _quickActionBtn(
                    Icons.copy_rounded,
                    'نسخ الرقم',
                    Colors.white70,
                    () async {
                      await Clipboard.setData(ClipboardData(text: phone));
                      _toast('تم نسخ الرقم');
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // ── رقائق هادئة: تاريخ الإنشاء / آخر تواصل / المدينة / الميزانية ──
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _metaChip(
                  Icons.calendar_today_rounded,
                  _fmtDate(_lead!['CreatedAt']),
                ),
                if (lastContact.isNotEmpty)
                  _metaChip(
                    Icons.history_rounded,
                    'آخر تواصل: ${_fmtDate(_lead!['LastContactDate'])}',
                  ),
                if (city.isNotEmpty) _metaChip(Icons.location_on_rounded, city),
                if (budget.isNotEmpty)
                  _metaChip(Icons.payments_rounded, budget),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickActionBtn(
    IconData icon,
    String label,
    Color c,
    VoidCallback onTap,
  ) {
    return _quickActionShell(Icon(icon, color: c, size: 20), label, c, onTap);
  }

  Widget _faQuickActionBtn(
    FaIconData icon,
    String label,
    Color c,
    VoidCallback onTap,
  ) {
    return _quickActionShell(FaIcon(icon, color: c, size: 20), label, c, onTap);
  }

  // خانة إجراء موحدة: حدود خفيفة، والاسم يصغر بـ FittedBox ولا يُقص أبدًا
  Widget _quickActionShell(
    Widget icon,
    String label,
    Color c,
    VoidCallback onTap,
  ) {
    return Material(
      color: c.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.withValues(alpha: 0.38)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: c,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaChip(IconData icon, String text) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width - 32,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AppColors.goldLight),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.3,
                  color: Color(0xFFF1EDE2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionsRow() {
    final contactColor = AppColors.classicInfo(_isDark);
    final contactedColor = AppColors.classicWarning(_isDark);
    final assignColor = _isDark ? AppPalette.purple200 : AppStatus.editPending;
    final convertColor = AppColors.classicSuccess(_isDark);
    final rejectColor = AppColors.classicError(_isDark);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card(_isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.bolt_rounded,
                  size: 16,
                  color: AppColors.classicGold(_isDark),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'إجراءات سريعة',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.classicSuccess(_isDark)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'بدون موافقة مدير - مباشر',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppColors.classicSuccess(_isDark),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _actionChip(
                Icons.record_voice_over_rounded,
                'تسجيل تواصل',
                contactColor,
                _openInteractionSheet,
              ),
              if (_status != LeadsService.statusContacted)
                _actionChip(
                  Icons.phone_callback_rounded,
                  'تم التواصل',
                  contactedColor,
                  () => _quickStatus(LeadsService.statusContacted),
                ),
              _actionChip(
                Icons.assignment_ind_rounded,
                'إسناد موظف',
                assignColor,
                _openAssignSheet,
              ),
              if (_canConvert)
                _actionChip(
                  Icons.rocket_launch_rounded,
                  'تحويل لعميل فعلي',
                  convertColor,
                  _openConvertSheet,
                  isPrimary: true,
                ),
              if (_status != LeadsService.statusRejected)
                _actionChip(
                  Icons.block_rounded,
                  'رفض مباشر',
                  rejectColor,
                  _confirmReject,
                ),
            ],
          ),
        ],
      ),
    );
  }

  // تم إلغاء بانر طلب المدير - نحتفظ بالدالة كـ stub عشان عدد الأسطر
  Widget _buildPendingRejectBanner() {
    return const SizedBox.shrink();
  }

  // تم إلغاء منطق اعتماد طلب الرفض - نحتفظ كـ stub
  Future<void> _decideReject(int requestId, bool approve) async {
    return;
  }

  Widget _actionChip(
    IconData icon,
    String label,
    Color c,
    VoidCallback onTap, {
    bool isPrimary = false,
  }) {
    final bg = c.withValues(alpha: _isDark ? 0.22 : 0.14);
    return ConstrainedBox(
      // عرض الصفحة ناقص حشوة الصفحة والكارت — الرقاقة لا تتجاوز الكارت أبدًا
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width - 60,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _busy
              ? null
              : () {
                  AppHaptics.tap();
                  onTap();
                },
          borderRadius: BorderRadius.circular(24),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: isPrimary ? 18 : 12,
              vertical: isPrimary ? 11 : 8,
            ),
            decoration: BoxDecoration(
              color: isPrimary ? c : bg,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: c.withValues(alpha: isPrimary ? 1 : 0.55),
                width: isPrimary ? 0 : 1.2,
              ),
              boxShadow: isPrimary
                  ? [
                      BoxShadow(
                        color: c.withValues(alpha: 0.32),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: isPrimary
                      ? (c.computeLuminance() > 0.30
                            ? AppColors.navy
                            : Colors.white)
                      : c,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: isPrimary
                            ? (c.computeLuminance() > 0.30
                                  ? AppColors.navy
                                  : Colors.white)
                            : c,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSection(String title, IconData icon, List<Widget> children) {
    // خلايا فارغة مخفية، والباقي شبكة موسومة عمودين بخطوط فاصلة هادئة
    final visible = children.where((w) => w is! SizedBox).toList();
    final dividerColor = AppColors.textSecondary(_isDark)
        .withValues(alpha: 0.14);
    final rows = <Widget>[];
    for (var i = 0; i < visible.length; i += 2) {
      final pair = visible.skip(i).take(2).toList();
      if (rows.isNotEmpty) {
        rows.add(Divider(height: 1, thickness: 1, color: dividerColor));
        rows.add(const SizedBox(height: 10));
      }
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: pair[0]),
              if (pair.length == 2) ...[
                VerticalDivider(
                  width: 25,
                  thickness: 1,
                  indent: 2,
                  endIndent: 10,
                  color: dividerColor,
                ),
                Expanded(child: pair[1]),
              ] else
                const Expanded(child: SizedBox()),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      width: double.infinity,
      child: AppCard(
        padding: EdgeInsets.zero,
        radius: AppRadius.xxl,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: AppSectionHeader(title: title, icon: icon),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              child: Divider(
                height: 1,
                thickness: 1,
                color: AppColors.gold.withValues(alpha: 0.30),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rows,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _info(String label, dynamic value, {bool ltr = false}) {
    if (value == null || '$value'.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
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
              color: AppColors.textSecondary(_isDark),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Directionality(
              textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
              child: Text(
                '$value',
                textAlign: TextAlign.start,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.35,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text(_isDark),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // عنوان قسم موحد للكروت: أيقونة ذهبية في مربع هادئ + عنوان واضح
  Widget _cardHeader(IconData icon, String title, {Widget? trailing}) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppColors.gold.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: AppColors.gold),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ],
    );
  }

  // زر إجراء باسم ظاهر يصغر بـ FittedBox ولا يُقص
  Widget _cardActionBtn(IconData icon, String label, VoidCallback onPressed) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, maxLines: 1, style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  Widget _buildAssignmentCard() {
    final name = '${_lead?['AssignedEmployeeName'] ?? 'غير مسند'}';
    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: AppRadius.xxl,
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor:
                (_isDark ? AppPalette.purple200 : AppStatus.editPending)
                    .withValues(alpha: 0.15),
            child: Icon(
              Icons.badge_rounded,
              color: _isDark ? AppPalette.purple200 : AppStatus.editPending,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'الموظف المسؤول',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary(_isDark),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    height: 1.3,
                    color: AppColors.classicText(_isDark),
                  ),
                ),
              ],
            ),
          ),
          if (_canEdit && !_locked) ...[
            const SizedBox(width: 8),
            _cardActionBtn(Icons.edit_rounded, 'تغيير', _openAssignSheet),
          ],
        ],
      ),
    );
  }

  Widget _buildNotesCard() {
    final notes = '${_lead?['Notes'] ?? ''}';
    final feedback = '${_lead?['Feedback'] ?? ''}';
    final rejected = '${_lead?['RejectedReason'] ?? ''}';
    final dividerColor = AppColors.textSecondary(_isDark)
        .withValues(alpha: 0.14);
    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: AppRadius.xxl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            Icons.sticky_note_2_rounded,
            'ملاحظات',
            trailing: (_canEdit && !_locked)
                ? _cardActionBtn(Icons.edit_note_rounded, 'تعديل', _editNotes)
                : null,
          ),
          const SizedBox(height: 10),
          Text(
            notes.isEmpty ? 'لا توجد ملاحظات' : notes,
            style: TextStyle(
              fontSize: 13,
              color: notes.isEmpty
                  ? AppColors.textSecondary(_isDark)
                  : AppColors.text(_isDark),
              height: 1.5,
            ),
          ),
          if (feedback.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(height: 1, thickness: 1, color: dividerColor),
            const SizedBox(height: 10),
            Text(
              'فيدباك',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.textSecondary(_isDark),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              feedback,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.classicText(_isDark),
              ),
            ),
          ],
          if (rejected.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(height: 1, thickness: 1, color: dividerColor),
            const SizedBox(height: 10),
            Text(
              'سبب الرفض',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.classicError(_isDark),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              rejected,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.classicError(_isDark),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildConvertedLinks() {
    final oppId = _lead?['ConvertedOpportunityId'];
    final partyId = _lead?['ConvertedPartyId'];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.classicSuccess(_isDark).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.classicSuccess(_isDark).withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: AppColors.classicSuccess(_isDark),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تم التحويل',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: AppColors.classicSuccess(_isDark),
                  ),
                ),
              ),
            ],
          ),
          if (_lead?['ConvertedDate'] != null) ...[
            const SizedBox(height: 6),
            Text(
              'بتاريخ ${_fmtDate(_lead!['ConvertedDate'])} بواسطة ${_lead!['ConvertedBy'] ?? ''}',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.classicText(_isDark),
              ),
            ),
          ],
          if (oppId != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () {
                  final id = oppId is int ? oppId : int.tryParse('$oppId');
                  if (id == null) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => OpportunityDetailsScreen(
                        opportunityId: id,
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.trending_up_rounded, size: 18),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('فتح الفرصة #$oppId', maxLines: 1),
                ),
              ),
            ),
          ],
          if (partyId != null)
            Text(
              'معرف العميل: #$partyId',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.classicText2(_isDark),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTimeline() {
    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: AppRadius.xxl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            Icons.timeline_rounded,
            'سجل التواصل',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_interactions.length}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: AppColors.classicGold(_isDark),
                    ),
                  ),
                ),
                if (_canEdit && !_locked)
                  _cardActionBtn(
                    Icons.add_circle_outline_rounded,
                    'إضافة',
                    _openInteractionSheet,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_interactions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'لا يوجد تواصلات بعد',
                  style: TextStyle(color: AppColors.textSecondary(_isDark)),
                ),
              ),
            )
          else
            ..._interactions.map(_timelineItem),
        ],
      ),
    );
  }

  Widget _timelineItem(dynamic raw) {
    final item = raw as Map<String, dynamic>;
    final type =
        '${item['InteractionType'] ?? item['interactionType'] ?? 'ملاحظة'}';
    final color = _interactionColor(type);
    final date = item['InteractionDate'] ?? item['CreatedAt'];
    final summary = '${item['Summary'] ?? ''}';
    final notes = '${item['Notes'] ?? ''}';
    final emp = '${item['EmployeeName'] ?? item['CreatedBy'] ?? ''}';
    final oldS = item['OldLeadStatus'];
    final newS = item['NewLeadStatus'];

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: type == LeadsService.typeWhatsApp
                ? FaIcon(FontAwesomeIcons.whatsapp, color: color, size: 20)
                : Icon(_interactionIcon(type), color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.inputFill(_isDark),
                borderRadius: BorderRadius.circular(14),
                border: Border(right: BorderSide(color: color, width: 3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          type,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: color,
                            fontSize: 13,
                            height: 1.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _fmtDate(date),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.3,
                            color: AppColors.textSecondary(_isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (summary.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        summary,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          height: 1.4,
                          color: AppColors.classicText(_isDark),
                        ),
                      ),
                    ),
                  if (notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        notes,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: AppColors.classicText(_isDark),
                        ),
                      ),
                    ),
                  if (emp.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        emp,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary(_isDark),
                        ),
                      ),
                    ),
                  if (oldS != null || newS != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'الحالة: ${oldS ?? '—'} ← ${newS ?? '—'}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.classicText(_isDark),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _interactionColor(String type) {
    switch (type) {
      case LeadsService.typeCall:
        return AppColors.classicInfo(_isDark);
      case LeadsService.typeWhatsApp:
        return AppColors.classicSuccess(_isDark);
      case LeadsService.typeAssigned:
        return _isDark ? AppColors.infoLight : AppColors.classicInfo(false);
      case LeadsService.typeRejected:
        return AppColors.classicError(_isDark);
      case LeadsService.typeConverted:
        return _isDark ? AppPalette.purple200 : AppStatus.editPending;
      case LeadsService.typeFollowUp:
        return AppColors.classicWarning(_isDark);
      default:
        return AppColors.classicText2(_isDark);
    }
  }

  IconData _interactionIcon(String type) {
    switch (type) {
      case LeadsService.typeCall:
        return Icons.phone;
      case LeadsService.typeWhatsApp:
        return Icons.chat;
      case LeadsService.typeAssigned:
        return Icons.assignment_ind;
      case LeadsService.typeRejected:
        return Icons.cancel;
      case LeadsService.typeConverted:
        return Icons.transform;
      case LeadsService.typeFollowUp:
        return Icons.event_repeat;
      default:
        return Icons.sticky_note_2;
    }
  }

  /// تاريخ بصيغة عربية مقروءة في سطر واحد
  /// (مثال: 21 ديسمبر 2026 • 1:49 ص) بدل الصيغة الخام من الخادم.
  String _fmtDate(dynamic v) {
    if (v == null || '$v'.trim().isEmpty) return '—';
    final raw = '$v'.trim();
    DateTime? dt = v is DateTime ? v : DateTime.tryParse(raw);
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
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'ص' : 'م';
    return '${local.day} ${months[local.month - 1]} ${local.year} • $hour12:$minute $period';
  }
}
