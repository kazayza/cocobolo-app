import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/hr_parity_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/design_kit.dart';
import 'hr_common.dart';

/// معالجة الرواتب فرعًا فرعًا — مرآة شاشة معالجة الويب:
/// شهر وفرع إلزامي (وصفر هو «بدون فرع»)، لوحة تقدم الفروع،
/// حساب بلا حفظ، اختيار الموظفين ومكافأة داخل الراتب لكل
/// مختار، ثم حفظ الكشف للمراجعة بلقطة BranchID على الخادم.
/// الصافي = الأساسي + مكافآت داخل الراتب − (غياب + تأخير +
/// أقساط سلف + جزاءات)، بلا بدلات أو إضافي أو ضريبة/تأمينات.
class PayrollProcessingScreen extends StatefulWidget {
  final int userId;
  final String username;
  final String? initialMonth;

  /// بيانات معاينة جاهزة للاختبارات البصرية — بلا شبكة عند تمريرها.
  final Map<String, dynamic>? previewData;

  const PayrollProcessingScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialMonth,
    this.previewData,
  });

  @override
  State<PayrollProcessingScreen> createState() =>
      _PayrollProcessingScreenState();
}

class _PayrollProcessingScreenState extends State<PayrollProcessingScreen> {
  final HrParityService _service = HrParityService();
  final Map<int, TextEditingController> _bonusCtrls = {};

  String _month = hrMonthKey(DateTime.now());
  List<Map<String, dynamic>> _branches = [];
  List<Map<String, dynamic>> _board = [];
  int? _branchId;
  List<Map<String, dynamic>> _rows = [];
  final Set<int> _selected = {};
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _savedRun;

  bool get _isDark => hrIsDark();
  bool get _canProcess => PermissionService().canProcessPayroll;

  String get _branchName {
    for (final branch in _branches) {
      if (hrInt(branch['BranchID']) == _branchId) {
        return hrStr(branch['BranchName'], 'فرع');
      }
    }
    return _branchId == 0 ? 'بدون فرع' : '';
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialMonth != null) _month = widget.initialMonth!;
    final preview = widget.previewData;
    if (preview != null) {
      _month = hrStr(preview['month'], _month);
      _branches = hrRows(preview['branches']);
      _board = hrRows(preview['board']);
      _branchId = preview['branchId'] == null
          ? null
          : hrInt(preview['branchId']);
      _rows = hrRows(preview['rows']);
      for (final row in _rows) {
        final id = hrInt(row['EmployeeID']);
        if (row['HasExistingPayroll'] != true) _selected.add(id);
        _bonusCtrls[id] = TextEditingController(
          text: hrNum(row['BonusInPayroll']) == 0
              ? ''
              : hrMoney(row['BonusInPayroll']),
        );
      }
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    for (final controller in _bonusCtrls.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    AppSnackbar.show(
      context,
      message,
      type: error ? AppSnackType.error : AppSnackType.success,
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getPayrollBranches(),
        _service.getBranchBoard(_month),
      ]);
      if (!mounted) return;
      setState(() {
        _branches = results[0];
        _board = results[1];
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

  Future<void> _changeMonth(String month) async {
    setState(() {
      _month = month;
      _rows = [];
      _selected.clear();
      _savedRun = null;
    });
    await _load();
  }

  void _changeBranch(int? branchId) {
    setState(() {
      _branchId = branchId;
      _rows = [];
      _selected.clear();
      _savedRun = null;
    });
  }

  Future<void> _calculate() async {
    if (_branchId == null) {
      _snack('اختر الفرع أولًا قبل معالجة المرتبات', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final rows = await _service.calculateBranch(_month, _branchId!);
      if (!mounted) return;
      for (final controller in _bonusCtrls.values) {
        controller.dispose();
      }
      _bonusCtrls.clear();
      setState(() {
        _rows = rows;
        _selected
          ..clear()
          ..addAll(rows
              .where((r) =>
                  r['HasExistingPayroll'] != true &&
                  hrStr(r['Warning']).isEmpty)
              .map((r) => hrInt(r['EmployeeID'])));
        for (final row in rows) {
          _bonusCtrls[hrInt(row['EmployeeID'])] =
              TextEditingController();
        }
        _savedRun = null;
      });
      if (rows.isEmpty) {
        _snack('لا يوجد موظفون نشطون في فرع «$_branchName»');
      }
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  double _bonusOf(int employeeId) =>
      double.tryParse(_bonusCtrls[employeeId]?.text.trim() ?? '') ?? 0;

  double _netOf(Map<String, dynamic> row) {
    final id = hrInt(row['EmployeeID']);
    return hrNum(row['BasicSalary']) +
        _bonusOf(id) -
        hrNum(row['AbsenceDeduction']) -
        hrNum(row['LateDeduction']) -
        hrNum(row['LoanDeduction']) -
        hrNum(row['PenaltyDeduction']);
  }

  Future<void> _save() async {
    if (_branchId == null) {
      _snack('اختر الفرع أولًا قبل معالجة المرتبات', error: true);
      return;
    }
    if (_selected.isEmpty) {
      _snack('اختر موظفًا واحدًا على الأقل لحفظ الكشف', error: true);
      return;
    }
    for (final id in _selected) {
      final text = _bonusCtrls[id]?.text.trim() ?? '';
      final bonus = text.isEmpty ? 0 : double.tryParse(text);
      if (bonus == null || bonus < 0) {
        _snack('قيمة مكافأة داخل الراتب غير صالحة لأحد المختارين',
            error: true);
        return;
      }
    }
    final selectedRows =
        _rows.where((r) => _selected.contains(hrInt(r['EmployeeID'])));
    final totalNet =
        selectedRows.fold<double>(0, (sum, r) => sum + _netOf(r));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.classicCard(_isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        title: Text(
          'حفظ كشف رواتب «$_branchName»',
          style: hrText(_isDark,
              size: AppType.title, weight: FontWeight.w800),
        ),
        content: Text(
          'سيُحفظ كشف ${hrMonthLabel(_month)} لفرع «$_branchName» '
          'بعدد ${_selected.length} موظف وبإجمالي صافي '
          '${hrMoney(totalNet)} جنيهًا، بحالة «قيد المراجعة» '
          'لاعتماده من الأدمن أو مدير الحسابات. متابعة؟',
          style: hrText(_isDark),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('إلغاء', style: hrText(_isDark)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.classicGoldChampagne,
              foregroundColor: AppColors.navy,
            ),
            child: const Text('حفظ للمراجعة'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      final run = await _service.createBranchRun(
        month: _month,
        branchId: _branchId!,
        items: [
          for (final id in _selected)
            {
              'employeeId': id,
              'bonusInPayroll': _bonusOf(id),
              'bonusDescription': 'مكافأة داخل الراتب',
            },
        ],
      );
      if (!mounted) return;
      setState(() => _savedRun = run);
      _snack(
        'تم حفظ كشف «$_branchName» بعدد ${hrInt(run['count'])} '
        'موظف وإجمالي صافي ${hrMoney(run['totalNet'])} جنيهًا',
      );
      await _load();
      await _calculate();
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.payrollProcessing),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: hrAppBar(
        context,
        title: 'معالجة الرواتب',
        route: FormNames.payrollProcessing,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _loading || _busy ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const AppLoading()
          : _error != null
              ? AppError(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.lg,
                      AppSpacing.page,
                      AppSpacing.xxl,
                    ),
                    children: [
                      hrAnchor(
                        isDark,
                        title: 'رواتب فرعًا فرعًا',
                        subtitle:
                            'اختر الشهر والفرع، ثم احسب وراجع قبل الحفظ',
                        icon: Icons.account_tree_rounded,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _buildSelectionCard(isDark),
                      const SizedBox(height: AppSpacing.lg),
                      _buildBoardCard(isDark),
                      if (_rows.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        _buildRowsCard(isDark),
                      ],
                      if (_savedRun != null) ...[
                        const SizedBox(height: AppSpacing.lg),
                        hrNotice(
                          isDark,
                          icon: Icons.check_circle_rounded,
                          text: 'حُفظ الكشف رقم '
                              '${hrInt(_savedRun!['runId'])} لفرع '
                              '«${hrStr(_savedRun!['branchName'], _branchName)}» '
                              'وهو الآن قيد المراجعة.',
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _buildSelectionCard(bool isDark) {
    return hrCard(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'الشهر والفرع',
            style: hrText(isDark,
                size: AppType.title, weight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.sm),
          hrMonthPicker(
            isDark,
            month: _month,
            onChanged: _busy ? (_) {} : _changeMonth,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'الفرع إلزامي — لا توجد معالجة لكل الفروع معًا، '
            'و«بدون فرع» مجموعة صريحة لمن لا فرع لهم.',
            style: hrCaption(isDark),
          ),
          const SizedBox(height: AppSpacing.md),
          hrBranchChips(
            isDark,
            branches: _branches,
            selected: _branchId,
            onChanged: _busy ? (_) {} : _changeBranch,
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: hrPrimaryButton(
              isDark,
              label: _branchId == null
                  ? 'اختر الفرع أولًا'
                  : 'حساب رواتب «$_branchName»',
              icon: Icons.calculate_rounded,
              busy: _busy,
              onPressed: _branchId == null ? null : _calculate,
            ),
          ),
          if (!_canProcess) ...[
            const SizedBox(height: AppSpacing.md),
            hrNotice(
              isDark,
              warning: true,
              text: 'يمكنك الحساب والمعاينة، أما حفظ الكشف فلمعالجي '
                  'الرواتب فقط.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBoardCard(bool isDark) {
    return hrCard(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'تقدم ${hrMonthLabel(_month)} فرعًا فرعًا',
            style: hrText(isDark,
                size: AppType.title, weight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_board.isEmpty)
            Text('لا توجد فروع نشطة', style: hrCaption(isDark))
          else
            for (var i = 0; i < _board.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.sm),
              _boardRow(isDark, _board[i]),
            ],
        ],
      ),
    );
  }

  Widget _boardRow(bool isDark, Map<String, dynamic> row) {
    final branchId = hrInt(row['BranchID']);
    final selected = _branchId == branchId;
    return InkWell(
      onTap: _busy ? null : () => _changeBranch(branchId),
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected
                ? AppColors.classicGold(isDark)
                : AppColors.classicBorder(isDark),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  branchId == 0
                      ? Icons.person_off_rounded
                      : Icons.storefront_rounded,
                  size: 18,
                  color: AppColors.classicGold(isDark),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    hrStr(row['BranchName'], 'فرع'),
                    style: hrText(isDark, weight: FontWeight.w800),
                  ),
                ),
                Text(
                  '${hrMoney(row['TotalNet'])} جـ',
                  style: hrText(isDark, weight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                _miniCount(isDark, 'نشطون', row['ActiveEmployees']),
                _miniCount(isDark, 'محسوبون', row['CalculatedCount']),
                _miniCount(isDark, 'قيد المراجعة', row['PendingCount']),
                _miniCount(isDark, 'معتمد', row['ApprovedCount']),
                _miniCount(isDark, 'مدفوع', row['PaidCount']),
                if (row['LatestRunID'] != null)
                  _miniCount(isDark, 'آخر كشف', row['LatestRunID']),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniCount(bool isDark, String label, dynamic value) {
    return Text(
      '$label: ${hrInt(value)}',
      style: hrCaption(isDark),
    );
  }

  Widget _buildRowsCard(bool isDark) {
    final selectable = _rows
        .where((r) =>
            r['HasExistingPayroll'] != true &&
            hrStr(r['Warning']).isEmpty)
        .toList();
    final selectedNet = _rows
        .where((r) => _selected.contains(hrInt(r['EmployeeID'])))
        .fold<double>(0, (sum, r) => sum + _netOf(r));
    return hrCard(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'حساب «$_branchName» — ${hrMonthLabel(_month)}',
                  style: hrText(isDark,
                      size: AppType.title, weight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          if (_selected.length == selectable.length) {
                            _selected.clear();
                          } else {
                            _selected
                              ..clear()
                              ..addAll(selectable
                                  .map((r) => hrInt(r['EmployeeID'])));
                          }
                        }),
                child: Text(
                  _selected.length == selectable.length
                      ? 'إلغاء الكل'
                      : 'تحديد الكل',
                  style: hrText(isDark,
                      color: AppColors.classicGold(isDark),
                      weight: FontWeight.w800),
                ),
              ),
            ],
          ),
          Text(
            'الصافي = الأساسي + مكافأة داخل الراتب − (غياب + تأخير '
            '+ أقساط سلف + جزاءات).',
            style: hrCaption(isDark),
          ),
          const SizedBox(height: AppSpacing.md),
          for (var i = 0; i < _rows.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            _employeeRow(isDark, _rows[i]),
          ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: Text(
                  'المختارون: ${_selected.length} — إجمالي الصافي',
                  style: hrText(isDark, weight: FontWeight.w700),
                ),
              ),
              Text(
                '${hrMoney(selectedNet)} جـ',
                style: hrText(isDark,
                    size: AppType.title, weight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: hrPrimaryButton(
              isDark,
              label: 'حفظ الكشف للمراجعة',
              icon: Icons.save_rounded,
              busy: _busy,
              onPressed:
                  _canProcess && _selected.isNotEmpty ? _save : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _employeeRow(bool isDark, Map<String, dynamic> row) {
    final id = hrInt(row['EmployeeID']);
    final existing = row['HasExistingPayroll'] == true;
    final warning = hrStr(row['Warning']);
    final selectable = !existing && warning.isEmpty;
    final selected = _selected.contains(id);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: selected
              ? AppColors.classicGold(isDark)
              : AppColors.classicBorder(isDark),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: !selectable || _busy
                    ? null
                    : (v) => setState(() {
                          if (v == true) {
                            _selected.add(id);
                          } else {
                            _selected.remove(id);
                          }
                        }),
                activeColor: AppColors.classicGoldChampagne,
                checkColor: AppColors.navy,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hrStr(row['EmployeeName'], 'موظف'),
                      style: hrText(isDark, weight: FontWeight.w800),
                    ),
                    Text(
                      [
                        hrStr(row['Department']),
                        'حضور ${hrInt(row['PresentDays'])} من '
                            '${hrInt(row['WorkingDaysInMonth'])} يوم عمل',
                        if (row['IsManualAttendance'] == true)
                          'حضور يدوي',
                      ].where((s) => s.isNotEmpty).join(' • '),
                      style: hrCaption(isDark),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('الصافي', style: hrCaption(isDark)),
                  Text(
                    '${hrMoney(_netOf(row))} جـ',
                    style: hrText(isDark,
                        size: AppType.title, weight: FontWeight.w800),
                  ),
                ],
              ),
            ],
          ),
          if (warning.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            hrNotice(isDark, warning: true, text: warning),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              _amount(isDark, 'الأساسي', row['BasicSalary']),
              _amount(isDark, 'خصم غياب', row['AbsenceDeduction'],
                  negative: true),
              _amount(isDark, 'خصم تأخير', row['LateDeduction'],
                  negative: true),
              _amount(isDark, 'أقساط سلف', row['LoanDeduction'],
                  negative: true),
              _amount(isDark, 'جزاءات', row['PenaltyDeduction'],
                  negative: true),
            ],
          ),
          if (selectable) ...[
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _bonusCtrls[id],
              enabled: selected && !_busy,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                    RegExp(r'^\d*\.?\d{0,2}')),
              ],
              onChanged: (_) => setState(() {}),
              style: hrText(isDark),
              decoration: InputDecoration(
                labelText: 'مكافأة داخل الراتب (اختيارية)',
                hintText: '0',
                labelStyle: hrCaption(isDark),
                hintStyle: hrCaption(isDark),
                prefixIcon: Icon(Icons.card_giftcard_rounded,
                    color: AppColors.classicGold(isDark)),
                suffixText: 'جـ',
                filled: true,
                fillColor: AppColors.classicCard(isDark),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide:
                      BorderSide(color: AppColors.classicBorder(isDark)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide:
                      BorderSide(color: AppColors.classicBorder(isDark)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide:
                      BorderSide(color: AppColors.classicGold(isDark)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _amount(
    bool isDark,
    String label,
    dynamic value, {
    bool negative = false,
  }) {
    final amount = hrNum(value);
    return Text(
      '$label: ${negative && amount > 0 ? '−' : ''}${hrMoney(amount)} جـ',
      style: hrCaption(
        isDark,
        color: negative && amount > 0
            ? AppColors.classicError(isDark)
            : null,
      ),
    );
  }
}
