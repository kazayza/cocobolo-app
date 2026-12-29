import 'package:flutter/material.dart';
import '../widgets/app_snackbar.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../widgets/design_kit.dart';
import '../services/delivery_service.dart';
import '../services/permission_service.dart';
import 'general_tasks_screen.dart';
import '../widgets/record_delivery_dialog.dart';
import '../services/theme_service.dart';
import '../widgets/app_states.dart';
import 'invoice/invoice_details_screen.dart';

class DeliveryDetailsScreen extends StatefulWidget {
  final int transactionId;
  final String username;

  const DeliveryDetailsScreen({
    super.key,
    required this.transactionId,
    required this.username,
  });

  @override
  State<DeliveryDetailsScreen> createState() => _DeliveryDetailsScreenState();
}

class _DeliveryDetailsScreenState extends State<DeliveryDetailsScreen> {
  final DeliveryService _service = DeliveryService();
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>> _scheduleRequests = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _employees = <Map<String, dynamic>>[];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isDark => ThemeService().isDarkMode;
  Map<String, dynamic> get _capabilities => _map(_data?['capabilities']);
  bool _can(String key) => _capabilities[key] == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  int _int(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  double _num(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? 0;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getDelivery(widget.transactionId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
      try {
        final sched =
            await _service.getScheduleRequests(widget.transactionId);
        if (mounted) {
          setState(() {
            _scheduleRequests = ((sched['rows'] as List?) ?? const [])
                .map<Map<String, dynamic>>(_map)
                .toList();
          });
        }
      } catch (_) {}
      if (_can('canEditFull')) {
        try {
          _employees = await _service.getEmployees();
          if (mounted) setState(() {});
        } catch (_) {}
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _requestPermission() async {
    await _run(() => _service.requestPermission(widget.transactionId));
  }

  Future<void> _grantPermission() async {
    await _run(() => _service.grantPermission(widget.transactionId));
  }

  Future<void> _confirm() async {
    await _showConfirmDialog();
  }

  // Item 1/3 (Pkg1): recording now goes through the per-line record-event
  // dialog (dispositions + live coverage) as the primary path.
  Future<void> _showConfirmDialog() async {
    final data = _data!;
    final products = ((data['Products'] as List?) ?? const [])
        .map<Map<String, dynamic>>(_map)
        .toList();
    final saved = await showRecordDeliveryDialog(
      context,
      transactionId: widget.transactionId,
      products: products,
      employees: _employees,
      canSeeAmounts: _can('canSeeAmounts'),
      canEditFull: _can('canEditFull'),
      canOverrideRemaining: _can('canOverrideRemaining'),
      permissionGranted:
          data['LastPermissionAction'] == 'DeliveryPermissionGranted',
      initialEmployeeId: data['DeliveryEmployeeId'] is num
          ? (data['DeliveryEmployeeId'] as num).toInt()
          : null,
    );
    if (saved && mounted) await _load();
  }

  // Item 2 (Pkg1): void a delivery event — Admin/AccountManager only
  // (capability canVoidDelivery), mandatory reason.
  Future<void> _voidEvent(Map<String, dynamic> event) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('إلغاء حدث تسليم',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: _inputDecoration('سبب الإلغاء (إلزامي)', Icons.block_rounded),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('تراجع'),
          ),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(dialogContext, true);
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
            ),
            child: const Text('إلغاء الحدث'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final reason = ctrl.text.trim();
    ctrl.dispose();
    await _run(() => _service.voidEvent(
          id: widget.transactionId,
          deliveryId: _int(event['DeliveryId']),
          reason: reason,
        ));
  }

  // Item 6 (Pkg2): create a schedule-change request.
  Future<void> _createScheduleRequest() async {
    final data = _data!;
    final products = ((data['Products'] as List?) ?? const [])
        .map<Map<String, dynamic>>(_map)
        .where((pr) => _num(pr['RemainingQty']) > 0.0005)
        .toList();
    final reasonCtrl = TextEditingController();
    DateTime? proposedDue;
    final lineDates = <int, DateTime?>{};
    final lineCustom = <int, bool>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: Text('طلب تعديل موعد / تقسيم',
              style: TextStyle(fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('التاريخ الكلي المقترح (اختياري)',
                      style: TextStyle(fontSize: 12)),
                  subtitle: Text(
                      proposedDue == null
                          ? 'لا تغيير'
                          : DateFormat('d MMMM yyyy', 'ar').format(proposedDue!),
                      style: TextStyle(fontSize: 11)),
                  trailing: IconButton(
                    icon: const Icon(Icons.calendar_month_rounded),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: dialogContext,
                        initialDate: proposedDue ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate:
                            DateTime.now().add(const Duration(days: 730)),
                      );
                      if (picked != null) {
                        setDialogState(() => proposedDue = picked);
                      }
                    },
                  ),
                ),
                for (final pr in products) ...[
                  const Divider(height: 8),
                  Row(children: [
                    Expanded(
                      child: Text(
                        '${pr['ProductName'] ?? ''} — موعده: ${_date(pr['ScheduledDate'])}${pr['ScheduledDateIsCustom'] == true ? ' (خاص)' : ''}',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                    if (lineCustom[_int(pr['DetailID'])] == true)
                      TextButton(
                        onPressed: () => setDialogState(() {
                          lineCustom[_int(pr['DetailID'])] = false;
                          lineDates[_int(pr['DetailID'])] = null;
                        }),
                        child: Text('اتباع تاريخ الفاتورة',
                            style: TextStyle(fontSize: 11)),
                      ),
                    IconButton(
                      icon: const Icon(Icons.calendar_month_rounded,
                          size: 19),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: dialogContext,
                          initialDate:
                              lineDates[_int(pr['DetailID'])] ??
                                  DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate:
                              DateTime.now().add(const Duration(days: 730)),
                        );
                        if (picked != null) {
                          setDialogState(() {
                            lineDates[_int(pr['DetailID'])] = picked;
                            lineCustom[_int(pr['DetailID'])] = true;
                          });
                        }
                      },
                    ),
                  ]),
                  if (lineCustom[_int(pr['DetailID'])] == true)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        'المقترح: ${DateFormat('d MMMM yyyy', 'ar').format(lineDates[_int(pr['DetailID'])]!)}',
                        style: TextStyle(
                            fontSize: 11, color: AppColors.warning),
                      ),
                    ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 3,
                  decoration: _inputDecoration('سبب طلب التعديل (إلزامي)', Icons.notes_rounded),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (reasonCtrl.text.trim().isEmpty) return;
                Navigator.pop(dialogContext, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
              ),
              child: const Text('إرسال الطلب'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final lines = <Map<String, dynamic>>[
      for (final entry in lineCustom.entries)
        if (entry.value || lineDates[entry.key] != null)
          {
            'transactionDetailId': entry.key,
            'proposedDate': lineDates[entry.key]?.toIso8601String(),
            'proposedIsCustom': entry.value,
          },
    ];
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    await _run(() => _service.createScheduleRequest(
          id: widget.transactionId,
          reason: reason,
          proposedDueDate: proposedDue,
          lines: lines,
        ));
  }

  // Item 6 (Pkg2): decide a schedule-change request with editable finals.
  Future<void> _decideScheduleRequest(Map<String, dynamic> request) async {
    Map<String, dynamic> approval;
    try {
      approval = await _service.getScheduleApproval(_int(request['Id']));
    } catch (error) {
      if (mounted) _message(error.toString(), error: true);
      return;
    }
    if (!mounted) return;
    final reqMap = _map(approval['Request']);
    final currentLines = ((approval['CurrentLines'] as List?) ?? const [])
        .map<Map<String, dynamic>>(_map)
        .toList();
    final proposedByDetail = <int, Map<String, dynamic>>{};
    for (final l in ((reqMap['Lines'] as List?) ?? const [])
        .map<Map<String, dynamic>>(_map)) {
      proposedByDetail[_int(l['TransactionDetailId'])] = l;
    }
    final finalDates = <int, DateTime?>{};
    final finalCustom = <int, bool>{};
    for (final entry in proposedByDetail.entries) {
      finalCustom[entry.key] = entry.value['ProposedIsCustom'] == true;
      finalDates[entry.key] = entry.value['ProposedDate'] == null
          ? null
          : DateTime.tryParse('${entry.value['ProposedDate']}');
    }
    DateTime? finalDue = reqMap['ProposedDueDate'] == null
        ? null
        : DateTime.tryParse('${reqMap['ProposedDueDate']}');
    final noteCtrl = TextEditingController();
    final decision = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: Text('اعتماد طلب تعديل المواعيد',
              style: TextStyle(fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 540,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('السبب: ${reqMap['Reason'] ?? ''}',
                    style: TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                      'التاريخ الكلي الحالي (الحقيقي): ${_date(approval['CurrentDueDate'])}',
                      style: TextStyle(fontSize: 11.5)),
                  subtitle: Text(
                      'النهائي: ${finalDue == null ? 'لا تغيير' : DateFormat('d MMMM yyyy', 'ar').format(finalDue!)}',
                      style: TextStyle(fontSize: 11)),
                  trailing: IconButton(
                    icon: const Icon(Icons.calendar_month_rounded),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: dialogContext,
                        initialDate: finalDue ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate:
                            DateTime.now().add(const Duration(days: 730)),
                      );
                      if (picked != null) {
                        setDialogState(() => finalDue = picked);
                      }
                    },
                  ),
                ),
                for (final line in currentLines) ...[
                  const Divider(height: 8),
                  Text(
                    '${line['ProductName'] ?? ''} — الحالي الحقيقي: ${_date(line['CurrentDate'])}${line['CurrentIsCustom'] == true ? ' (خاص)' : ''} — متبقٍّ ${_num(line['RemainingQty'])}',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  if (proposedByDetail
                      .containsKey(_int(line['TransactionDetailId'])))
                    Row(children: [
                      Expanded(
                        child: Text(
                          finalCustom[_int(line['TransactionDetailId'])] ==
                                  true
                              ? 'النهائي: ${finalDates[_int(line['TransactionDetailId'])] == null ? '—' : DateFormat('d MMMM yyyy', 'ar').format(finalDates[_int(line['TransactionDetailId'])]!)}'
                              : 'النهائي: اتباع تاريخ الفاتورة',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setDialogState(() {
                          finalCustom[_int(line['TransactionDetailId'])] =
                              false;
                          finalDates[_int(line['TransactionDetailId'])] =
                              null;
                        }),
                        child: Text('اتباع الفاتورة',
                            style: TextStyle(fontSize: 11)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.calendar_month_rounded,
                            size: 19),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: dialogContext,
                            initialDate:
                                finalDates[_int(line['TransactionDetailId'])] ??
                                    DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now()
                                .add(const Duration(days: 730)),
                          );
                          if (picked != null) {
                            setDialogState(() {
                              finalDates[_int(line['TransactionDetailId'])] =
                                  picked;
                              finalCustom[_int(line['TransactionDetailId'])] =
                                  true;
                            });
                          }
                        },
                      ),
                    ]),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: _inputDecoration('ملاحظة القرار (إلزامية عند الرفض)', Icons.gavel_rounded),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, null),
              child: Text('إغلاق'),
            ),
            OutlinedButton(
              onPressed: () {
                if (noteCtrl.text.trim().isEmpty) return;
                Navigator.pop(dialogContext, false);
              },
              child: Text('رفض الطلب',
                  style: TextStyle(color: AppColors.error)),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
              ),
              child: const Text('اعتماد وتطبيق'),
            ),
          ],
        ),
      ),
    );
    if (decision == null) return;
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    final finalLines = <Map<String, dynamic>>[
      for (final entry in proposedByDetail.entries)
        {
          'transactionDetailId': entry.key,
          'finalDate': finalDates[entry.key]?.toIso8601String(),
          'finalIsCustom': finalCustom[entry.key] ?? false,
        },
    ];
    await _run(() => _service.decideScheduleRequest(
          requestId: _int(request['Id']),
          approve: decision,
          finalDueDate: finalDue,
          finalLines: finalLines,
          note: note.isEmpty ? null : note,
        ));
  }

  Future<void> _edit() async {
    String status = '${_data?['DeliveryStatus'] ?? 'pending'}';
    if (status != 'returned' && status != 'delivered') status = 'pending';
    int? employeeId = _data?['DeliveryEmployeeId'] is num
        ? (_data!['DeliveryEmployeeId'] as num).toInt()
        : null;
    final notes =
        TextEditingController(text: '${_data?['DeliveredNotes'] ?? ''}');
    final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _isDark ? AppPalette.slate800 : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, MediaQuery.of(sheetContext).viewInsets.bottom + 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppSectionHeader(
                title: 'تعديل بيانات التسليم',
                icon: Icons.edit_rounded,
              ),
              const SizedBox(height: 16),
              Text(
                'الحالة',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary(_isDark),
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                for (final option in const <(String, String, IconData)>[
                  ('pending', 'قيد التسليم', Icons.local_shipping_rounded),
                  ('returned', 'مرتجع', Icons.undo_rounded),
                  ('delivered', 'تم التسليم', Icons.check_circle_rounded),
                ]) ...[
                  if (option.$1 != 'pending') const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () => setSheetState(() => status = option.$1),
                      borderRadius: AppRadius.all(AppRadius.md),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.md,
                        ),
                        decoration: BoxDecoration(
                          color: status == option.$1
                              ? AppColors.navy
                              : (_isDark
                                  ? Colors.white.withValues(alpha: 0.03)
                                  : AppPalette.slate50),
                          borderRadius: AppRadius.all(AppRadius.md),
                          border: Border.all(
                            color: status == option.$1
                                ? AppColors.gold
                                : AppColors.divider(_isDark),
                            width: status == option.$1 ? 1.4 : 1,
                          ),
                        ),
                        child: Column(children: [
                          Icon(option.$3, size: 20, color: AppColors.gold),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              option.$2,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: status == option.$1
                                    ? Colors.white
                                    : AppColors.text(_isDark),
                              ),
                            ),
                          ),
                          if (status == option.$1) ...[
                            const SizedBox(height: 4),
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.gold,
                            ),
                          ],
                        ]),
                      ),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: 12),
              if (_employees.isNotEmpty)
                DropdownButtonFormField<int?>(
                  initialValue: employeeId,
                  decoration: _inputDecoration(
                      'مندوب التسليم', Icons.person_rounded),
                  items: [
                    const DropdownMenuItem<int?>(
                        value: null, child: Text('بدون تحديد')),
                    ..._employees.map((employee) => DropdownMenuItem<int?>(
                          value: _int(employee['EmployeeID']),
                          child: Text('${employee['FullName'] ?? ''}'),
                        )),
                  ],
                  onChanged: (value) =>
                      setSheetState(() => employeeId = value),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: notes,
                maxLines: 3,
                decoration:
                    _inputDecoration('ملاحظات', Icons.notes_rounded),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(sheetContext, true),
                  icon: const Icon(Icons.save_rounded),
                  label: const Text(
                    'حفظ التعديلات',
                    style:
                        TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.navy,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.all(AppRadius.lg),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (save != true) return;
    await _run(() => _service.updateDelivery(
          id: widget.transactionId,
          status: status,
          deliveryEmployeeId: employeeId,
          notes: notes.text.trim(),
        ));
  }

  Future<void> _run(Future<Map<String, dynamic>> Function() action) async {
    setState(() => _busy = true);
    try {
      final result = await action();
      if (!mounted) return;
      _message('${result['message'] ?? 'تمت العملية بنجاح'}');
      await _load();
    } catch (error) {
      if (mounted) _message(error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text, {bool error = false}) {
    AppSnackbar.show(context, text, type: AppSnackbar.typeFor(error ? AppColors.error : AppColors.success), backgroundColor: error ? AppColors.error : AppColors.success);
  }

  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: AppColors.textSecondary(_isDark),
        fontSize: 11.5,
      ),
      prefixIcon: Icon(icon, color: AppColors.goldDark, size: 19),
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
    );
  }

  Widget _goldCapsule(String label) {
    return Container(
      margin: const EdgeInsets.symmetric(
        vertical: AppSpacing.sm + 2,
        horizontal: AppSpacing.sm,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.gold,
        borderRadius: AppRadius.all(AppRadius.pill),
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: AppColors.navy,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = '${_data?['DeliveryStatus'] ?? 'upcoming'}';
    return Scaffold(
      backgroundColor: _isDark ? AppPalette.navyInk : AppPalette.slate100,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        title: Row(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.2),
                borderRadius: AppRadius.all(AppRadius.xs),
              ),
              child: const Icon(
                Icons.local_shipping_rounded,
                color: AppColors.gold,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'تفاصيل التسليم',
                      maxLines: 1,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Text(
                    '#${widget.transactionId} • متابعة التسليم',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (_data != null) _goldCapsule(_statusLabel(status)),
          if (_data != null && _can('canEditFull'))
            IconButton(
              onPressed: _busy ? null : _edit,
              icon: const Icon(Icons.edit_rounded),
              tooltip: 'تعديل',
            ),
          IconButton(
            tooltip: 'تكليف جديد',
            icon: const Icon(Icons.add_task_rounded),
            color: AppColors.gold,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GeneralTasksScreen(
                    userId: PermissionService().userId ?? 0,
                    username: widget.username,
                    presetLinkedType: 'Delivery',
                    presetLinkedId: widget.transactionId,
                    autoOpenCreate: true,
                  ),
                ),
              );
            },
          ),
          IconButton(
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
          ),
        ],
      ),
      bottomNavigationBar: _data == null || _loading || _error != null
          ? null
          : _bottomBar(),
      body: Stack(children: [
        if (_loading)
          const AppLoading(message: 'جاري تحميل تفاصيل التسليم')
        else if (_error != null)
          AppError(message: _error!, onRetry: _load)
        else
          _body(),
        if (_busy)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.28),
              child: const Center(child: CircularProgressIndicator()),
            ),
          ),
      ]),
    );
  }

  Widget _bottomBar() {
    final data = _data!;
    final status = '${data['DeliveryStatus'] ?? 'upcoming'}';
    final delivered = status == 'delivered';
    final pending = data['HasPendingPermissionRequest'] == true;
    final remaining = _num(data['RemainingAmount']);
    final showGrant =
        !delivered && pending && _can('canOverrideRemaining');
    final showConfirm = !delivered && _can('canConfirmDelivery');
    final summary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '${_statusLabel(status)} • موعد التسليم ${_date(data['DueDate'])}',
          style: TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary(_isDark),
          ),
        ),
        Text(
          _can('canSeeAmounts')
              ? 'المتبقي ${_money(data['RemainingAmount'])}'
              : '${data['ClientName'] ?? '—'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: _isDark ? AppColors.gold : AppColors.navy,
          ),
        ),
      ],
    );
    final buttons = <Widget>[
      if (showGrant)
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _grantPermission,
            icon: const Icon(Icons.approval_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('منح إذن التسليم', maxLines: 1),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.all(AppRadius.lg),
                side: const BorderSide(color: AppColors.gold),
              ),
            ),
          ),
        ),
      if (showGrant && showConfirm) const SizedBox(width: 10),
      if (showConfirm)
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy ? null : _confirm,
            icon: const Icon(Icons.check_circle_rounded, size: 18),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                remaining > 0 &&
                        !_can('canOverrideRemaining') &&
                        data['LastPermissionAction'] !=
                            'DeliveryPermissionGranted'
                    ? 'طلب إذن التسليم'
                    : 'تأكيد التسليم',
                maxLines: 1,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              disabledBackgroundColor: AppColors.gold,
              disabledForegroundColor: AppColors.navy,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.all(AppRadius.lg),
              ),
            ),
          ),
        ),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm + 2,
        AppSpacing.lg,
        AppSpacing.md + 2,
      ),
      decoration: BoxDecoration(
        color: _isDark ? AppPalette.slate800 : Colors.white,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: buttons.isEmpty
            ? summary
            : _largeFont
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      summary,
                      const SizedBox(height: 8),
                      Row(children: buttons),
                    ],
                  )
                : Row(
                    children: <Widget>[
                      Expanded(child: summary),
                      const SizedBox(width: 10),
                      ...buttons,
                    ],
                  ),
      ),
    );
  }

  Widget _body() {
    final data = _data!;
    final status = '${data['DeliveryStatus'] ?? 'upcoming'}';
    final delivered = status == 'delivered';
    final pending = data['HasPendingPermissionRequest'] == true;
    final products = (data['Products'] as List? ?? const [])
        .map<Map<String, dynamic>>(_map)
        .toList();
    final progress = _map(data['Progress']);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          _hero(data, status, delivered, pending, progress),
          const SizedBox(height: AppSpacing.lg),
          _section(
            title: 'بيانات الفاتورة والتسليم',
            icon: Icons.receipt_long_rounded,
            children: [
              _infoGrid(<_InfoItem>[
                _InfoItem('تاريخ الفاتورة', _date(data['TransactionDate']),
                    Icons.receipt_long_rounded),
                _InfoItem('موعد التسليم', _date(data['DueDate']),
                    Icons.event_rounded),
                if (data['DeliveredAt'] != null)
                  _InfoItem('تاريخ التسليم', _date(data['DeliveredAt']),
                      Icons.check_circle_rounded),
                _InfoItem('موظف المبيعات', '${data['SalesEmployeeName'] ?? '—'}',
                    Icons.person_rounded),
                _InfoItem(
                    'مندوب التسليم',
                    '${data['DeliveryEmployeeName'] ?? 'غير محدد'}',
                    Icons.local_shipping_rounded),
                if ((data['DeliveredNotes'] ?? '').toString().isNotEmpty)
                  _InfoItem('ملاحظات التسليم', '${data['DeliveredNotes']}',
                      Icons.notes_rounded),
              ]),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _section(
            title: 'بيانات العميل',
            icon: Icons.person_rounded,
            children: [
              _infoGrid(<_InfoItem>[
                _InfoItem(
                    'الاسم', '${data['ClientName'] ?? '—'}', Icons.person_rounded),
                if ((data['Phone'] ?? '').toString().isNotEmpty)
                  _InfoItem('الهاتف', '${data['Phone']}', Icons.call_rounded,
                      ltr: true),
                if ((data['Phone2'] ?? '').toString().isNotEmpty)
                  _InfoItem('هاتف إضافي', '${data['Phone2']}',
                      Icons.call_rounded,
                      ltr: true),
                if ((data['Address'] ?? '').toString().isNotEmpty)
                  _InfoItem('العنوان', '${data['Address']}',
                      Icons.location_on_rounded),
              ]),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _section(
            title: 'الأصناف (${products.length})',
            icon: Icons.inventory_2_rounded,
            children: [
              if (products.isEmpty)
                const Text('لا توجد أصناف', style: TextStyle(fontSize: 12))
              else
                for (var i = 0; i < products.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.sm),
                  _productCard(products[i]),
                ],
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          // Item 8 (Pkg1): delivery progress summary from the API Progress block
          _section(
            title: 'تقدم التسليم',
            icon: Icons.local_shipping_rounded,
            children: [
              _metricGrid(<_InfoItem>[
                _InfoItem('إجمالي المفوتر',
                    '${_num(progress['TotalInvoicedQty'])}',
                    Icons.inventory_2_rounded),
                _InfoItem('المقبول', '${_num(progress['TotalDeliveredQty'])}',
                    Icons.check_circle_rounded),
                _InfoItem('داخل الصيانة', '${_num(progress['TotalInLoopQty'])}',
                    Icons.build_circle_rounded),
                _InfoItem('المُسوّى', '${_num(progress['TotalSettledQty'])}',
                    Icons.verified_rounded),
                _InfoItem('المتبقي', '${_num(progress['TotalRemainingQty'])}',
                    Icons.hourglass_top_rounded,
                    highlighted: true),
                _InfoItem('عدد الأحداث', '${_int(progress['EventCount'])}',
                    Icons.history_rounded),
              ]),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          // Item 8 + Item 2: events history (actual dates are facts — never masked)
          _section(
            title: 'سجل أحداث التسليم',
            icon: Icons.history_rounded,
            children: [
              if (((data['Events'] as List?) ?? const []).isEmpty)
                const Text('لا توجد أحداث تسليم مسجلة',
                    style: TextStyle(fontSize: 12))
              else
                for (final event in ((data['Events'] as List?) ?? const [])
                    .map<Map<String, dynamic>>(_map))
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _eventCard(event),
                  ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _section(
            title: 'سجلات الصيانة',
            icon: Icons.build_circle_rounded,
            children: [
              if (((data['Maintenance'] as List?) ?? const []).isEmpty)
                const Text('لا توجد سجلات صيانة',
                    style: TextStyle(fontSize: 12))
              else
                for (final m in ((data['Maintenance'] as List?) ?? const [])
                    .map<Map<String, dynamic>>(_map))
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _subCard(
                      _infoGrid(<_InfoItem>[
                        _InfoItem('تصنيف السبب', '${m['ReasonClass'] ?? '—'}',
                            Icons.build_circle_rounded),
                        _InfoItem('الحالة', '${m['Status'] ?? '—'}',
                            Icons.info_rounded),
                        _InfoItem('الكمية', '${_num(m['Quantity'])}',
                            Icons.inventory_2_rounded),
                        if ((m['IssueDescription'] ?? '')
                            .toString()
                            .isNotEmpty)
                          _InfoItem('وصف المشكلة', '${m['IssueDescription']}',
                              Icons.notes_rounded),
                      ]),
                    ),
                  ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _section(
            title: 'رسوم التعديل',
            icon: Icons.receipt_long_rounded,
            children: [
              if (((data['Charges'] as List?) ?? const []).isEmpty)
                const Text('لا توجد رسوم تعديل',
                    style: TextStyle(fontSize: 12))
              else
                for (final ch in ((data['Charges'] as List?) ?? const [])
                    .map<Map<String, dynamic>>(_map))
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _subCard(
                      _infoGrid(<_InfoItem>[
                        _InfoItem(
                            'وصف الرسم',
                            '${ch['ChargeDescription'] ?? 'رسم تعديل'}',
                            Icons.receipt_long_rounded),
                        _InfoItem('الحالة', '${ch['Status'] ?? '—'}',
                            Icons.info_rounded),
                        _InfoItem(
                          'القيمة',
                          _can('canSeeAmounts') && ch['ChargeAmount'] != null
                              ? _money(ch['ChargeAmount'])
                              : 'الحالة فقط',
                          Icons.payments_outlined,
                        ),
                      ]),
                    ),
                  ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          // Item 6 (Pkg2): schedule-change requests section
          _section(
            title: 'طلبات تعديل المواعيد',
            icon: Icons.schedule_rounded,
            children: [
              if (_scheduleRequests.any((r) => r['Status'] == 'Pending')) ...[
                StatusBadge(
                    label: 'طلب تعديل موعد قيد الانتظار',
                    color: AppColors.warning,
                    small: true),
                const SizedBox(height: AppSpacing.sm),
              ],
              if (_scheduleRequests.isEmpty)
                const Text('لا توجد طلبات تعديل مواعيد',
                    style: TextStyle(fontSize: 12))
              else
                for (final r in _scheduleRequests)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _scheduleRequestCard(r),
                  ),
              if (_can('canRequestScheduleChange') &&
                  !_scheduleRequests.any((r) => r['Status'] == 'Pending')) ...[
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _createScheduleRequest,
                    icon: const Icon(Icons.schedule_rounded, size: 17),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('طلب تعديل موعد / تقسيم', maxLines: 1),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.all(AppRadius.md),
                        side: const BorderSide(color: AppColors.gold),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _section(
            title: 'إجراءات سريعة',
            icon: Icons.bolt_rounded,
            children: [
              Row(children: [
                if ((data['Phone'] ?? '').toString().isNotEmpty) ...[
                  Expanded(
                    child: _actionButton(
                      label: 'اتصال',
                      icon: const Icon(Icons.call_rounded, size: 18),
                      onPressed: () => _call('${data['Phone']}'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _actionButton(
                      label: 'واتساب',
                      icon: const FaIcon(
                        FontAwesomeIcons.whatsapp,
                        color: AppColors.whatsapp,
                        size: 18,
                      ),
                      onPressed: () => _whatsapp('${data['Phone']}'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: _actionButton(
                    label: 'الفاتورة',
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => InvoiceDetailsScreen(
                          transactionId: widget.transactionId,
                          username: widget.username,
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ],
          ),
        ],
      ),
    );
  }

  Widget _hero(
    Map<String, dynamic> data,
    String status,
    bool delivered,
    bool pending,
    Map<String, dynamic> progress,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${data['ReferenceNumber'] ?? '#${data['TransactionID']}'}',
                      style: const TextStyle(
                          fontSize: 11.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${data['ClientName'] ?? '—'}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _can('canSeeAmounts')
                          ? 'المبلغ المتبقي'
                          : 'الكمية المتبقية للتسليم',
                      style: const TextStyle(
                          fontSize: 11.5, color: Colors.white70),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        _can('canSeeAmounts')
                            ? _money(data['RemainingAmount'])
                            : '${_num(progress['TotalRemainingQty'])}',
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: AppColors.gold,
                          height: 1.15,
                        ),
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
                  children: <Widget>[
                    Icon(
                      delivered
                          ? Icons.check_circle_rounded
                          : Icons.local_shipping_rounded,
                      color: AppColors.gold,
                      size: 22,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _statusLabel(status),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'الحالة',
                      style: TextStyle(fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final pillWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: Icons.event_rounded,
                      label: 'موعد التسليم',
                      value: _date(data['DueDate']),
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: Icons.person_rounded,
                      label: 'مندوب التسليم',
                      value: '${data['DeliveryEmployeeName'] ?? 'غير محدد'}',
                      isHighlighted: pending,
                    ),
                  ),
                  if (_can('canSeeAmounts')) ...[
                    SizedBox(
                      width: pillWidth,
                      child: _glassPill(
                        icon: Icons.receipt_long_rounded,
                        label: 'الإجمالي',
                        value: _money(data['GrandTotal']),
                      ),
                    ),
                    SizedBox(
                      width: pillWidth,
                      child: _glassPill(
                        icon: Icons.payments_outlined,
                        label: 'المدفوع',
                        value: _money(data['PaidAmount']),
                        isHighlighted: true,
                      ),
                    ),
                  ],
                  if (pending)
                    SizedBox(
                      width: pillWidth,
                      child: _glassPill(
                        icon: Icons.hourglass_top_rounded,
                        label: 'إذن التسليم',
                        value: 'طلب إذن قيد الانتظار',
                        isHighlighted: true,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _glassPill({
    required IconData icon,
    required String label,
    required String value,
    bool isHighlighted = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: isHighlighted
            ? AppColors.gold.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(
          color: isHighlighted
              ? AppColors.gold.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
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

  Widget _productCard(Map<String, dynamic> product) {
    return _subCard(
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.16),
              borderRadius: AppRadius.all(AppRadius.sm),
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              color: AppColors.goldDark,
              size: 20,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${product['ProductName'] ?? '—'}',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w900),
                ),
                if ((product['AlternativeName'] ?? '').toString().isNotEmpty)
                  Text(
                    '${product['AlternativeName']}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary(_isDark),
                    ),
                  ),
              ],
            ),
          ),
          if (_can('canSeeAmounts'))
            AmountText(
              value: _money(product['TotalAmount']),
              color: _isDark ? AppColors.gold : AppColors.goldDark,
              size: 13,
            ),
        ]),
        const SizedBox(height: AppSpacing.md),
        _infoGrid(<_InfoItem>[
          _InfoItem('الكمية', '${product['Quantity'] ?? 0}',
              Icons.inventory_2_rounded),
          _InfoItem('مقبول', '${_num(product['DeliveredQty'])}',
              Icons.check_circle_rounded),
          _InfoItem('داخل الصيانة', '${_num(product['InLoopQty'])}',
              Icons.build_circle_rounded),
          _InfoItem('مُسوّى', '${_num(product['SettledQty'])}',
              Icons.verified_rounded),
          _InfoItem('متبقٍّ', '${_num(product['RemainingQty'])}',
              Icons.hourglass_top_rounded,
              highlighted: true),
          _InfoItem(
            'موعد التسليم',
            '${_date(product['ScheduledDate'])}'
            '${product['ScheduledDateIsCustom'] == true ? ' (موعد خاص)' : ''}'
            '${product['IsScheduleOverdue'] == true ? ' — متأخر' : ''}',
            Icons.event_rounded,
          ),
          if (product['LastDeliveryDate'] != null)
            _InfoItem('آخر تسليمة', _date(product['LastDeliveryDate']),
                Icons.history_rounded),
        ]),
      ]),
    );
  }

  Widget _eventCard(Map<String, dynamic> event) {
    final voided = event['IsVoided'] == true;
    final items = ((event['Items'] as List?) ?? const [])
        .map<Map<String, dynamic>>(_map)
        .toList();
    return _subCard(
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(
            voided ? Icons.block_rounded : Icons.check_circle_rounded,
            color: voided ? AppColors.error : AppColors.success,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${_date(event['DeliveryDate'])} — ${event['DeliveryEmployeeName'] ?? ''}${voided ? ' (ملغي)' : ''}',
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
          ),
        ]),
        if (items.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          _infoGrid(<_InfoItem>[
            for (final it in items)
              _InfoItem(
                '${it['ProductName'] ?? ''}',
                'مقبول ${_num(it['AcceptedQty'])} / راجع ${_num(it['ReturnedManufacturingQty']) + _num(it['ReturnedHandlingQty']) + _num(it['ReturnedModificationQty'])}',
                Icons.inventory_2_rounded,
              ),
          ]),
        ],
        if (!voided && _can('canVoidDelivery')) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _voidEvent(event),
              icon: const Icon(Icons.undo_rounded,
                  color: AppColors.error, size: 17),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('إلغاء الحدث', maxLines: 1),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.md),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _scheduleRequestCard(Map<String, dynamic> r) {
    final canDecide =
        r['Status'] == 'Pending' && _can('canDecideScheduleChange');
    final canWithdraw = r['Status'] == 'Pending' &&
        '${r['RequesterUserName'] ?? ''}' == widget.username;
    return _subCard(
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _infoGrid(<_InfoItem>[
          _InfoItem('الحالة', '${r['Status'] ?? '—'}', Icons.info_rounded),
          _InfoItem(
              'مقدم الطلب',
              '${r['RequesterName'] ?? r['RequesterUserName'] ?? '—'}',
              Icons.person_rounded),
          if ((r['Reason'] ?? '').toString().isNotEmpty)
            _InfoItem('السبب', '${r['Reason']}', Icons.notes_rounded),
          if (r['DecisionNote'] != null)
            _InfoItem('قرار', '${r['DecisionNote']}', Icons.gavel_rounded),
        ]),
        if (canDecide || canWithdraw) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(children: [
            if (canDecide)
              Expanded(
                child: _actionButton(
                  label: 'اعتماد / رفض',
                  icon: const Icon(Icons.gavel_rounded, size: 17),
                  onPressed:
                      _busy ? null : () => _decideScheduleRequest(r),
                ),
              ),
            if (canDecide && canWithdraw)
              const SizedBox(width: AppSpacing.sm),
            if (canWithdraw)
              Expanded(
                child: _actionButton(
                  label: 'سحب الطلب',
                  icon: const Icon(Icons.undo_rounded,
                      color: AppColors.error, size: 17),
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => _service.withdrawScheduleRequest(_int(r['Id']))),
                ),
              ),
          ]),
        ],
      ]),
    );
  }

  Widget _actionButton({
    required String label,
    required Widget icon,
    required VoidCallback? onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon,
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, maxLines: 1),
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.md),
          side: BorderSide(color: AppColors.divider(_isDark)),
        ),
      ),
    );
  }

  Widget _subCard(Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: _isDark
            ? Colors.white.withValues(alpha: 0.03)
            : AppPalette.slate50,
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: child,
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return AppCard(
      color: _isDark ? AppPalette.slate800 : Colors.white,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppSectionHeader(title: title, icon: icon),
        const SizedBox(height: AppSpacing.md),
        ...children,
      ]),
    );
  }

  Widget _infoGrid(List<_InfoItem> items) {
    final visible = items.where((item) => item.value.trim().isNotEmpty).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final cellWidth = _largeFont
            ? constraints.maxWidth
            : (constraints.maxWidth - AppSpacing.sm) / 2;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final item in visible)
              SizedBox(width: cellWidth, child: _infoCell(item)),
          ],
        );
      },
    );
  }

  Widget _infoCell(_InfoItem item) {
    final value = Text(
      item.value,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w800,
        color: item.highlighted ? AppColors.gold : AppColors.text(_isDark),
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: item.highlighted
            ? AppColors.navy
            : (_isDark
                ? Colors.white.withValues(alpha: 0.03)
                : Colors.white),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(
          color: item.highlighted
              ? AppColors.gold
              : AppColors.divider(_isDark),
          width: item.highlighted ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[
            Icon(item.icon, size: 15, color: AppColors.gold),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                item.label,
                style: TextStyle(
                  fontSize: 11,
                  color: item.highlighted
                      ? Colors.white70
                      : AppColors.textSecondary(_isDark),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          if (item.ltr)
            Directionality(textDirection: TextDirection.ltr, child: value)
          else
            value,
        ],
      ),
    );
  }

  Widget _metricGrid(List<_InfoItem> items) => _infoGrid(items);

  Future<void> _call(String phone) async => launchUrl(Uri.parse('tel:$phone'));

  Future<void> _whatsapp(String phone) async {
    var value = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (value.startsWith('0')) value = '2$value';
    await launchUrl(Uri.parse('https://wa.me/$value'),
        mode: LaunchMode.externalApplication);
  }

  String _statusLabel(String status) => switch (status) {
        'delivered' => 'تم التسليم',
        'overdue' => 'متأخر',
        'today' => 'اليوم',
        'soon' => 'خلال 3 أيام',
        'returned' => 'مرتجع',
        _ => 'قادم',
      };

  String _money(dynamic value) =>
      '${NumberFormat('#,##0.00').format(_num(value))} ج.م';

  String _date(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    return date == null ? 'غير محدد' : DateFormat('d MMMM yyyy', 'ar').format(date);
  }
}

class _InfoItem {
  final String label;
  final String value;
  final IconData icon;
  final bool ltr;
  final bool highlighted;

  const _InfoItem(this.label, this.value, this.icon,
      {this.ltr = false, this.highlighted = false});
}
