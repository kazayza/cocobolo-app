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
import 'opportunity_detail_screen.dart';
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
        _categories.isEmpty ? _oppService.getCategories() : Future.value(_categories),
        _taskTypes.isEmpty ? _oppService.getTaskTypes() : Future.value(_taskTypes),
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
        return AppColors.info;
      case LeadsService.statusAssigned:
        return AppStatus.editPending;
      case LeadsService.statusContacted:
        return AppColors.warning;
      case LeadsService.statusConverted:
        return AppColors.success;
      case LeadsService.statusRejected:
        return AppColors.error;
      default:
        return AppColors.neutral;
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
    _toast(ok ? (res['message'] ?? 'تم التحديث') : (res['message'] ?? 'فشل'),
        ok: ok);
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
    AppSnackbar.show(context, msg, type: AppSnackbar.typeFor(ok ? AppColors.success : AppColors.error), backgroundColor: ok ? AppColors.success : AppColors.error);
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
                    Text('تسجيل تواصل',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    Text('نوع التواصل', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: LeadsService.interactionTypes
                          .where((t) => t != LeadsService.typeConverted)
                          .map((t) {
                        final sel = type == t;
                        return ChoiceChip(
                          label: Text(t, style: TextStyle(fontSize: 12)),
                          selected: sel,
                          onSelected: (_) => setModal(() => type = t),
                          selectedColor: AppColors.gold.withValues(alpha: 0.35),
                        );
                      }).toList(),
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
                      decoration: _inputDeco('تحديث الحالة (اختياري)'),
                      items: [
                        DropdownMenuItem(
                            value: null,
                            child: Text('تلقائي حسب نوع التواصل',
                                style: TextStyle(fontSize: 13))),
                        DropdownMenuItem(
                            value: LeadsService.statusContacted,
                            child: Text(LeadsService.statusContacted,
                                style: TextStyle())),
                        DropdownMenuItem(
                            value: LeadsService.statusRejected,
                            child: Text(LeadsService.statusRejected,
                                style: TextStyle())),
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
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                          initialDate: DateTime.now().add(const Duration(days: 1)),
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
                          color: AppColors.textSecondary(_isDark)),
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
                              backgroundColor: AppColors.navy,
                              foregroundColor: Colors.white,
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
        return StatefulBuilder(builder: (ctx, setModal) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('إسناد الموظف المسؤول',
                    style: TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 320,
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
                        title: Text(name, style: TextStyle()),
                        subtitle: e['Department'] != null
                            ? Text('${e['Department']}',
                                style: TextStyle(fontSize: 11))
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
                          backgroundColor: AppColors.navy,
                          foregroundColor: Colors.white,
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
        });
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
          _employees.isEmpty ? LeadsService.getEmployees() : Future.value(_employees),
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
        return StatefulBuilder(builder: (ctx, setModal) {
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
                  Text('تحويل Lead → عميل + فرصة',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(
                    'حدد الموظف والمصدر والفئة ونوع المهمة والقيمة المتوقعة',
                    style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary(_isDark)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    value: empId,
                    isExpanded: true,
                    decoration: _inputDeco('الموظف المسؤول عن الفرصة *'),
                    items: _employees.map((e) {
                      final m = e as Map;
                      final id = _idOf(m, ['EmployeeId', 'EmployeeID']);
                      return DropdownMenuItem(
                        value: id ?? 0,
                        child: Text('${m['FullName']}',
                            style: TextStyle(fontSize: 13),
                            overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (v) => setModal(() => empId = v),
                  ),
                  const SizedBox(height: 10),
                  if (_sources.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: sourceId,
                      isExpanded: true,
                      decoration: _inputDeco('مصدر التواصل'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('—')),
                        ..._sources.map((e) {
                          final id = _idOf(e, ['SourceID', 'SourceId', 'id']);
                          return DropdownMenuItem(
                            value: id,
                            child: Text(_nameOf(e),
                                style: TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis),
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
                      decoration: _inputDeco('فئة الاهتمام'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('—')),
                        ..._categories.map((e) {
                          final id = _idOf(e, ['CategoryID', 'CategoryId', 'id']);
                          return DropdownMenuItem(
                            value: id,
                            child: Text(_nameOf(e),
                                style: TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis),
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
                      decoration: _inputDeco('نوع الإعلان'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('—')),
                        ..._adTypes.map((e) {
                          final id = _idOf(e, ['AdTypeID', 'AdTypeId', 'id']);
                          return DropdownMenuItem(
                            value: id,
                            child: Text(_nameOf(e),
                                style: TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis),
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
                      decoration: _inputDeco('نوع مهمة المتابعة'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('—')),
                        ..._taskTypes.map((e) {
                          final id = _idOf(e, ['TaskTypeID', 'TaskTypeId', 'id']);
                          return DropdownMenuItem(
                            value: id,
                            child: Text(_nameOf(e),
                                style: TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis),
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
                          child:
                              Text('تأكيد التحويل', style: TextStyle()),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        });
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
              title: Text('تم التحويل',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              content: Text('هل تريد فتح فرصة البيع #$id؟',
                  style: TextStyle()),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: Text('لاحقاً', style: TextStyle())),
                ElevatedButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: Text('فتح الفرصة', style: TextStyle())),
              ],
            ),
          );
          if (open == true && mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OpportunityDetailScreen(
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
        title: Row(children: [
          Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: AppColors.error.withValues(alpha: 0.12), shape: BoxShape.circle), child: const Icon(Icons.block_rounded, color: AppColors.error, size: 20)),
          const SizedBox(width: 10),
          Text('رفض الـ Lead مباشر', style: TextStyle(fontWeight: FontWeight.bold)),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.neutral.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)), child: Text('سيتم رفض الـ Lead مباشرة بدون إرسال طلب للمدير العام. الخسارة الحقيقية تكون في العملاء الفعليين بعد التحويل.', style: TextStyle(fontSize: 11, color: AppColors.neutral))),
          const SizedBox(height: 12),
          TextField(controller: ctrl, decoration: _inputDeco('سبب الرفض *'), style: TextStyle(), maxLines: 3),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text('إلغاء', style: TextStyle())),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), onPressed: () => Navigator.pop(c, true), child: Text('رفض مباشر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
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
              child: Text('إلغاء', style: TextStyle())),
          ElevatedButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('حفظ', style: TextStyle())),
        ],
      ),
    );
    if (ok == true) await _saveNotes(ctrl.text);
  }

  InputDecoration _inputDeco(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(fontSize: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );
  }


  // ── المنصة: تسمية عربية موحدة + أيقونة احترافية ──
  ({FaIconData? fa, IconData icon, String label, Color color}) _platformOf(
      String raw) {
    final v = raw.trim().toLowerCase();
    bool has(List<String> ks) => ks.any(v.contains);
    if (has(['facebook', 'فيسبوك', 'فيس بوك', 'meta', 'ميتا']))
      return (fa: FontAwesomeIcons.facebookF, icon: Icons.facebook, label: 'فيسبوك', color: const Color(0xFF1877F2));
    if (has(['whatsapp', 'واتساب', 'واتس']))
      return (fa: FontAwesomeIcons.whatsapp, icon: Icons.chat_rounded, label: 'واتساب', color: const Color(0xFF25D366));
    if (has(['instagram', 'انستجرام', 'إنستجرام', 'انستا']))
      return (fa: FontAwesomeIcons.instagram, icon: Icons.camera_alt_rounded, label: 'إنستجرام', color: const Color(0xFFE1306C));
    if (has(['tiktok', 'تيك توك', 'تيكتوك']))
      return (fa: FontAwesomeIcons.tiktok, icon: Icons.music_note_rounded, label: 'تيك توك', color: const Color(0xFF111111));
    if (has(['google', 'جوجل', 'قوقل']))
      return (fa: FontAwesomeIcons.google, icon: Icons.search_rounded, label: 'جوجل', color: const Color(0xFF4285F4));
    if (has(['snapchat', 'سناب']))
      return (fa: FontAwesomeIcons.snapchat, icon: Icons.camera_rounded, label: 'سناب شات', color: const Color(0xFFB7A600));
    if (has(['telegram', 'تليجرام', 'تلغرام']))
      return (fa: FontAwesomeIcons.telegram, icon: Icons.send_rounded, label: 'تليجرام', color: const Color(0xFF229ED9));
    if (has(['youtube', 'يوتيوب']))
      return (fa: FontAwesomeIcons.youtube, icon: Icons.play_circle_rounded, label: 'يوتيوب', color: const Color(0xFFFF0000));
    if (has(['twitter', 'تويتر']) || v == 'x')
      return (fa: FontAwesomeIcons.xTwitter, icon: Icons.alternate_email_rounded, label: 'إكس', color: const Color(0xFF111111));
    if (has(['website', 'web', 'موقع', 'الموقع']))
      return (fa: FontAwesomeIcons.globe, icon: Icons.language_rounded, label: 'الموقع الإلكتروني', color: AppColors.goldLight);
    if (has(['manual', 'يدوي', 'يدوى']))
      return (fa: null, icon: Icons.edit_note_rounded, label: 'إدخال يدوي', color: AppColors.goldLight);
    if (has(['phone', 'call', 'اتصال', 'هاتف', 'مكالمة']))
      return (fa: null, icon: Icons.call_rounded, label: 'اتصال هاتفي', color: AppColors.goldLight);
    return (fa: null, icon: Icons.public_rounded, label: raw.trim(), color: AppColors.goldLight);
  }

  Widget _platformChip(String raw) {
    final pl = _platformOf(raw);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: pl.color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: pl.color.withValues(alpha: 0.65)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (pl.fa != null)
          FaIcon(pl.fa, size: 14, color: pl.color)
        else
          Icon(pl.icon, size: 14, color: pl.color),
        const SizedBox(width: 5),
        Text(pl.label,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w900, color: pl.color)),
      ]),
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
                              padding:
                                  const EdgeInsets.fromLTRB(14, 14, 14, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                            if (_canEdit && !_locked) _buildActionsRow(),
                            if (_canEdit && !_locked) const SizedBox(height: 12),
                            // تم إلغاء بانر طلب المدير - الرفض مباشر الآن
                            _buildSection(
                              'بيانات العميل',
                              Icons.person_rounded,
                              [
                                _info('الاسم', _lead!['FullName']),
                                _info('الهاتف', _lead!['Phone'], ltr: true),
                                if (_lead!['Phone2'] != null)
                                  _info('هاتف 2', _lead!['Phone2'], ltr: true),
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
                                _info('المنصة', _lead!['Platform'] == null ? null : _platformOf('${_lead!['Platform']}').label),
                                _info('الحملة', _lead!['CampaignName']),
                                _info('الإعلان', _lead!['AdName']),
                                _info('المجموعة', _lead!['AdSetName']),
                                _info('الفورم', _lead!['FormName']),
                                _info('نوع المشروع', _lead!['ProjectType']),
                                _info('مرحلة المشروع', _lead!['ProjectStage']),
                                _info('الميزانية', _lead!['Budget']),
                                _info('متخذ القرار', _lead!['DecisionMaker']),
                                _info('أفضل وقت', _lead!['BestTimeToReach']),
                              ],
                            ),
                            const SizedBox(height: 12),
                            StaggeredReveal(index: 1, child: _buildAssignmentCard()),
                            const SizedBox(height: 12),
                            StaggeredReveal(index: 2, child: _buildNotesCard()),
                            const SizedBox(height: 12),
                            if (_lead!['IsConverted'] == true ||
                                _lead!['IsConverted'] == 1)
                              _buildConvertedLinks(),
                            if (_lead!['IsConverted'] == true ||
                                _lead!['IsConverted'] == 1)
                              const SizedBox(height: 12),
                            StaggeredReveal(index: 3, child: _buildTimeline()),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_busy)
                        Container(
                          color: Colors.black26,
                          child: const Center(
                              child: CircularProgressIndicator()),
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
    final initials =
        name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase();
    final phone = '${_lead?['Phone'] ?? ''}';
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
        padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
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
                        color: AppColors.gold.withValues(alpha: 0.45)),
                  ),
                  child: const Icon(Icons.arrow_forward_rounded,
                      size: 20, color: Color(0xFFF1EDE2)),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('تفاصيل العميل المحتمل',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                        color: Color(0xFFF1EDE2))),
              ),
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
                        color: AppColors.gold.withValues(alpha: 0.45)),
                  ),
                  child: const Icon(Icons.refresh_rounded,
                      size: 20, color: AppColors.goldLight),
                ),
              ),
            ]),
            const SizedBox(height: 18),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.gold, width: 2.5),
                ),
                child: Center(
                  child: Text(initials,
                      style: const TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w900,
                          color: AppColors.goldLight)),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                height: 1.2)),
                      ),
                      if (_lead?['Platform'] != null &&
                          '${_lead!['Platform']}'.trim().isNotEmpty) ...[
                        const SizedBox(width: 8),
                        _platformChip('${_lead!['Platform']}'),
                      ],
                    ]),
                    if (phone.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(phone,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.goldLight)),
                        ),
                      ),
                    ],
                    const SizedBox(height: 9),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      StatusBadge(
                          label: s,
                          color: color,
                          icon: _statusIcon(s),
                          filled: true),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.15)),
                        ),
                        child: Text('#${_lead!['LeadId']}',
                            style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white70,
                                fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                  child: _quickActionBtn(Icons.call_rounded, 'اتصال',
                      AppColors.infoLight, () => _launchTel(phone))),
              const SizedBox(width: 10),
              Expanded(
                  child: _faQuickActionBtn(FontAwesomeIcons.whatsapp,
                      'واتساب', AppColors.whatsapp,
                      () => _launchWhatsApp(phone))),
              const SizedBox(width: 10),
              Expanded(
                  child: _quickActionBtn(
                      Icons.copy_rounded, 'نسخ الرقم', Colors.white70,
                      () async {
                await Clipboard.setData(ClipboardData(text: phone));
                _toast('تم نسخ الرقم');
              })),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _metaChip(Icons.calendar_today_rounded,
                  _fmtDate(_lead!['CreatedAt'])),
              if (_lead!['LastContactDate'] != null)
                _metaChip(Icons.history_rounded,
                    'آخر تواصل: ${_fmtDate(_lead!['LastContactDate'])}'),
              if (_lead!['City'] != null)
                _metaChip(
                    Icons.location_on_rounded, '${_lead!['City']}'),
              if (_lead!['Budget'] != null)
                _metaChip(Icons.payments_rounded, '${_lead!['Budget']}'),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _quickActionBtn(
      IconData icon, String label, Color c, VoidCallback onTap) {
    return Material(
      color: c.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Icon(icon, color: c, size: 20),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700, color: c)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _faQuickActionBtn(
      FaIconData icon, String label, Color c, VoidCallback onTap) {
    return Material(
      color: c.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              FaIcon(icon, color: c, size: 20),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700, color: c)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.goldLight),
          const SizedBox(width: 4),
          Text(text,
              style: TextStyle(
                  fontSize: 11, color: const Color(0xFFF1EDE2))),
        ],
      ),
    );
  }

  Widget _buildActionsRow() {
    final contactColor = _isDark ? AppColors.gold : AppColors.info;
    final contactedColor = AppStatus.overdue;
    final assignColor = AppStatus.editPending;
    final convertColor = AppColors.success;
    final rejectColor = AppColors.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card(_isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.22)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: AppColors.gold.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)), child: Icon(Icons.bolt_rounded, size: 16, color: AppColors.gold)),
          const SizedBox(width: 8),
          Text('إجراءات سريعة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
          const Spacer(),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: AppColors.success.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)), child: Text('بدون موافقة مدير - مباشر', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.success))),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: [
          _actionChip(Icons.record_voice_over_rounded, 'تسجيل تواصل', contactColor, _openInteractionSheet),
          if (_status != LeadsService.statusContacted) _actionChip(Icons.phone_callback_rounded, 'تم التواصل', contactedColor, () => _quickStatus(LeadsService.statusContacted)),
          _actionChip(Icons.assignment_ind_rounded, 'إسناد موظف', assignColor, _openAssignSheet),
          if (_canConvert) _actionChip(Icons.rocket_launch_rounded, 'تحويل لعميل فعلي', convertColor, _openConvertSheet, isPrimary: true),
          if (_status != LeadsService.statusRejected) _actionChip(Icons.block_rounded, 'رفض مباشر', rejectColor, _confirmReject),
        ]),
      ]),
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

  Widget _actionChip(IconData icon, String label, Color c, VoidCallback onTap, {bool isPrimary = false}) {
    final bg = c.withValues(alpha: _isDark ? 0.22 : 0.14);
    return Material(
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
          padding: EdgeInsets.symmetric(horizontal: isPrimary ? 18 : 12, vertical: isPrimary ? 11 : 8),
          decoration: BoxDecoration(
            color: isPrimary ? c : bg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: c.withValues(alpha: isPrimary ? 1 : 0.55), width: isPrimary ? 0 : 1.2),
            boxShadow: isPrimary ? [BoxShadow(color: c.withValues(alpha: 0.32), blurRadius: 10, offset: const Offset(0, 4))] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: isPrimary ? Colors.white : c),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: isPrimary ? Colors.white : c, height: 1.1)),
          ]),
        ),
      ),
    );
  }

  Widget _buildSection(String title, IconData icon, List<Widget> children) {
    // خلايا فارغة مخفية، والباقي شبكة موسومة عمودين
    final visible = children.where((w) => w is! SizedBox).toList();
    final rows = <Widget>[];
    for (var i = 0; i < visible.length; i += 2) {
      final pair = visible.skip(i).take(2).toList();
      rows.add(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: pair[0]),
          if (pair.length == 2) ...[
            const SizedBox(width: 16),
            Expanded(child: pair[1]),
          ] else
            const Spacer(),
        ],
      ));
    }
    return SizedBox(
      width: double.infinity,
      child: AppCard(
        padding: EdgeInsets.zero,
        radius: AppRadius.xxl,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: AppSectionHeader(title: title, icon: icon),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: rows),
          ),
        ]),
      ),
    );
  }

  Widget _info(String label, dynamic value, {bool ltr = false}) {
    if (value == null || '$value'.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary(_isDark),
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Directionality(
              textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
              child: Text(
                '$value',
                textAlign: TextAlign.start,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text(_isDark)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssignmentCard() {
    final name = '${_lead?['AssignedEmployeeName'] ?? 'غير مسند'}';
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: AppRadius.lg,
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppStatus.editPending.withValues(alpha: 0.15),
            child: const Icon(Icons.badge, color: AppStatus.editPending),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('الموظف المسؤول',
                    style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary(_isDark))),
                Text(name,
                    style: TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 14)),
              ],
            ),
          ),
          if (_canEdit && !_locked)
            TextButton.icon(
              onPressed: _openAssignSheet,
              icon: const Icon(Icons.edit, size: 16),
              label: Text('تغيير', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  Widget _buildNotesCard() {
    final notes = '${_lead?['Notes'] ?? ''}';
    final feedback = '${_lead?['Feedback'] ?? ''}';
    final rejected = '${_lead?['RejectedReason'] ?? ''}';
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: AppRadius.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sticky_note_2_rounded, color: AppColors.gold, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text('ملاحظات',
                    style: TextStyle(fontWeight: FontWeight.w900)),
              ),
              if (_canEdit && !_locked)
                IconButton(
                  icon: const Icon(Icons.edit_note, size: 20),
                  onPressed: _editNotes,
                ),
            ],
          ),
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
            const SizedBox(height: 10),
            Text('فيدباك',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textSecondary(_isDark))),
            Text(feedback, style: TextStyle(fontSize: 13)),
          ],
          if (rejected.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('سبب الرفض',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.error)),
            Text(rejected,
                style: TextStyle(fontSize: 13, color: AppColors.error)),
          ],
        ],
      ),
    );
  }

  Widget _buildConvertedLinks() {
    final oppId = _lead?['ConvertedOpportunityId'];
    final partyId = _lead?['ConvertedPartyId'];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('تم التحويل',
              style: TextStyle(
                  fontWeight: FontWeight.w900, color: AppColors.success)),
          if (_lead?['ConvertedDate'] != null)
            Text('بتاريخ ${_fmtDate(_lead!['ConvertedDate'])} بواسطة ${_lead!['ConvertedBy'] ?? ''}',
                style: TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          if (oppId != null)
            TextButton.icon(
              onPressed: () {
                final id = oppId is int ? oppId : int.tryParse('$oppId');
                if (id == null) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OpportunityDetailScreen(
                      opportunityId: id,
                      userId: widget.userId,
                      username: widget.username,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.trending_up),
              label: Text('فتح الفرصة #$oppId', style: TextStyle()),
            ),
          if (partyId != null)
            Text('معرف العميل: #$partyId',
                style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildTimeline() {
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: AppRadius.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.timeline, color: AppColors.gold, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text('سجل التواصل',
                    style: TextStyle(fontWeight: FontWeight.w900)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('${_interactions.length}',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12)),
              ),
              if (_canEdit && !_locked) ...[
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: _openInteractionSheet,
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (_interactions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text('لا يوجد تواصلات بعد',
                    style: TextStyle(
                        color: AppColors.textSecondary(_isDark))),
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
    final type = '${item['InteractionType'] ?? item['interactionType'] ?? 'ملاحظة'}';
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
                borderRadius: BorderRadius.circular(12),
                border: Border(
                  right: BorderSide(color: color, width: 3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(type,
                            style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: color,
                                fontSize: 13)),
                      ),
                      Text(_fmtDate(date),
                          style: TextStyle(
                              fontSize: 10,
                              color: AppColors.textSecondary(_isDark))),
                    ],
                  ),
                  if (summary.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(summary,
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                  if (notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(notes,
                          style: TextStyle(fontSize: 12, height: 1.4)),
                    ),
                  if (emp.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(emp,
                          style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary(_isDark))),
                    ),
                  if (oldS != null || newS != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'الحالة: ${oldS ?? '—'} ← ${newS ?? '—'}',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700),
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
        return AppColors.info;
      case LeadsService.typeWhatsApp:
        return AppColors.success;
      case LeadsService.typeAssigned:
        return AppColors.infoLight;
      case LeadsService.typeRejected:
        return AppColors.error;
      case LeadsService.typeConverted:
        return AppStatus.editPending;
      case LeadsService.typeFollowUp:
        return AppColors.warning;
      default:
        return AppColors.neutral;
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
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
    ];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'ص' : 'م';
    return '${local.day} ${months[local.month - 1]} ${local.year} • $hour12:$minute $period';
  }
}
