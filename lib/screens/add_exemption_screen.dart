import 'package:flutter/material.dart';
import '../widgets/app_snackbar.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../core/network/api_client.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../services/exemption_service.dart';
import '../services/permission_service.dart';
import '../services/theme_service.dart';
import '../widgets/design_kit.dart';
import '../widgets/employee_picker.dart';
import 'hr/exemption_status.dart';

/// نموذج واحد «طلب إذن» إضافة وتعديل — لغة شاشة تعديل عرض السعر/
/// إضافة فاتورة البيع: شريط نافي بأيقونة ذهبية وكبسولة حالة، هيرو
/// متدرج بقيمة ذهبية كبيرة وحبوب زجاجية، كروت بيضاء بأقسام،
/// مدخلات slate بتركيز ذهبي، وشريط سفلي أبيض بزر حفظ ذهبي.
///
/// نفس الحقول والبوابات: وضع الإدارة (اختيار الموظف، خصم صريح،
/// ملاحظات — ويولد معتمدًا عند الإنشاء)، ووضع الموظف (طلب لنفسه،
/// إذن وانصراف مبكر بالساعات حتمًا، بلا خصم — قيد الاعتماد).
/// التعديل بنفس النموذج: الموظف يعدّل طلبه قيد الاعتماد، وصاحب
/// بوابة الإضافة/الاعتماد يعدّل ضمن نطاقه، والخادم يفرض ذلك.
///
/// هذا التصميم هو المرجع المعتمد من أحمد (2026-12-28): «أحسن
/// تصميم دلوقتي، مريحة وواضحة وألوانها تمام» — شريط نافي بأيقونة
/// ذهبية وكبسولة ذهبية، هيرو متدرج بقيمة ذهبية كبيرة وصندوق
/// زجاجي وحبوب زجاجية، كروت بيضاء بأقسام وبلاطات مختارها نافي
/// بحد ذهبي، مدخلات slate بتركيز ذهبي، شريط سفلي أبيض بزر
/// ذهبي. أي شاشة جديدة في كوكوبولو تتبع هذه اللغة بألوانها
/// وأزرارها، وأحمد هو الحكم على أي انحراف.
class AddExemptionScreen extends StatefulWidget {
  final String username;

  /// صف الطلب القائم عند التعديل؛ null عند الإضافة.
  final Map<String, dynamic>? existing;

  const AddExemptionScreen({
    super.key,
    required this.username,
    this.existing,
  });

  @override
  State<AddExemptionScreen> createState() => _AddExemptionScreenState();
}

class _AddExemptionScreenState extends State<AddExemptionScreen> {
  final ExemptionService _service = ExemptionService();
  final TextEditingController _descriptionController =
      TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  late final bool _managerMode;
  EmployeeOption? _employee;
  bool _employeesLoading = false;
  String? _employeesError;
  List<EmployeeOption> _employeeOptions = [];

  DateTime _date = DateTime.now();
  String _reason = '';
  bool _isFullDay = true;
  TimeOfDay _fromTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _toTime = const TimeOfDay(hour: 10, minute: 0);
  bool? _isDeducted; // null = افتراضي النوع (وضع الإدارة)
  bool _deductedTouched = false;
  bool _submitting = false;

  bool get _isDark => ThemeService().isDarkMode;
  bool get _isEdit => widget.existing != null;
  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;

  /// تغيير الموظف لبوابة الإضافة لغيره وحدها كما في الخادم.
  bool get _canChangeEmployee => PermissionService().canAddExemptions;

  /// الإذن والانصراف المبكر بالساعات حتمًا في وضع الموظف.
  bool get _forcedHourly =>
      !_managerMode &&
      (exemptionIsPermission(_reason) || exemptionIsEarlyLeave(_reason));

  bool get _effectiveFullDay => _forcedHourly ? false : _isFullDay;

  String get _statusLabel {
    if (!_isEdit) return _managerMode ? 'يُعتمد عند الحفظ' : 'طلب جديد';
    return exemptionStatusLabel(exemptionStatusKey(widget.existing!));
  }

  int get _rangeMinutes =>
      (_toTime.hour * 60 + _toTime.minute) -
      (_fromTime.hour * 60 + _fromTime.minute);

  double get _hours => _rangeMinutes / 60;

  bool get _rangeValid => _rangeMinutes >= 30 && _rangeMinutes <= 12 * 60;

  String _timeText(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  String get _rangeLabel =>
      'من ${_timeText(_fromTime)} إلى ${_timeText(_toTime)}';

  String get _durationLabel {
    if (_effectiveFullDay) return 'يوم كامل';
    if (!_rangeValid) return 'اختر الوقت';
    final hours = _rangeMinutes ~/ 60;
    final minutes = _rangeMinutes % 60;
    if (minutes == 0) return '$hours ساعة';
    if (hours == 0) return '$minutes دقيقة';
    return '$hours ساعة و$minutes دقيقة';
  }

  @override
  void initState() {
    super.initState();
    final perms = PermissionService();
    _managerMode =
        perms.canAddExemptions || (_isEdit && perms.canApproveExemptions);
    final existing = widget.existing;
    if (existing != null) {
      _reason = existing['ReasonCode']?.toString() ?? '';
      _date =
          DateTime.tryParse(existing['ExemptionDate']?.toString() ?? '') ??
              DateTime.now();
      _isFullDay = existing['IsFullDay'] != false && existing['IsFullDay'] != 0;
      _fromTime = _parseTime(existing['FromTime']) ?? _fromTime;
      final parsedTo = _parseTime(existing['ToTime']);
      if (parsedTo != null) {
        _toTime = parsedTo;
      } else {
        // طلب قديم بعدد ساعات فقط: النهاية = البداية + المدة.
        var oldHours = (existing['Hours'] as num?)?.toDouble() ?? 1;
        if (oldHours < 0.5) oldHours = 0.5;
        if (oldHours > 12) oldHours = 12;
        final endMinutes =
            _fromTime.hour * 60 + _fromTime.minute + (oldHours * 60).round();
        _toTime = TimeOfDay(
          hour: (endMinutes ~/ 60).clamp(0, 23),
          minute: endMinutes % 60,
        );
      }
      _isDeducted =
          existing['IsDeducted'] != false && existing['IsDeducted'] != 0;
      _deductedTouched = true;
      _descriptionController.text = existing['Description']?.toString() ?? '';
      _notesController.text = existing['Notes']?.toString() ?? '';
      final employeeId = (existing['EmployeeID'] as num?)?.toInt();
      if (employeeId != null) {
        _employee = EmployeeOption(
          id: employeeId,
          name: existing['EmployeeName']?.toString() ?? '',
          department: existing['Department']?.toString() ?? '',
        );
      }
    }
    if (_managerMode && _canChangeEmployee) _loadEmployees();
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    setState(() {
      _employeesLoading = true;
      _employeesError = null;
    });
    try {
      final options = await fetchActiveEmployeeOptions();
      if (!mounted) return;
      setState(() {
        _employeeOptions = options;
        _employeesLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _employeesError = 'فشل تحميل قائمة الموظفين';
        _employeesLoading = false;
      });
    }
  }

  void _onReasonChanged(String value) {
    setState(() {
      _reason = value;
      if (!_managerMode && exemptionIsErrand(value)) _isFullDay = true;
      if (_managerMode && !_deductedTouched) {
        _isDeducted = exemptionDefaultIsDeducted(value);
      }
    });
  }

  TimeOfDay? _parseTime(Object? raw) {
    final match =
        RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw?.toString() ?? '');
    if (match == null) return null;
    return TimeOfDay(
      hour: int.parse(match.group(1)!).clamp(0, 23),
      minute: int.parse(match.group(2)!).clamp(0, 59),
    );
  }

  Future<void> _pickTime({required bool isFrom}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isFrom ? _fromTime : _toTime,
      helpText: isFrom ? 'الساعات من' : 'الساعات إلى',
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _fromTime = picked;
      } else {
        _toTime = picked;
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickEmployee() async {
    final picked = await showEmployeePickerSheet(
      context,
      employees: _employeeOptions,
      title: 'اختيار الموظف',
    );
    if (picked != null) setState(() => _employee = picked);
  }

  Future<void> _submit() async {
    if (_managerMode && _employee == null) {
      _snack('اختر الموظف أولًا', error: true);
      return;
    }
    if (!exemptionReasonSuggestions.contains(_reason)) {
      _snack('اختر نوع الطلب: إذن، مأمورية، مهمة رسمية، أو انصراف مبكر',
          error: true);
      return;
    }
    if (!_effectiveFullDay && !_rangeValid) {
      _snack('اختر الساعات من وإلى: النهاية بعد البداية، والمدة بين نصف ساعة و12 ساعة',
          error: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      final employeeId = _managerMode ? _employee!.id : null;
      final date = DateFormat('yyyy-MM-dd').format(_date);
      final isDeducted = _managerMode
          ? (_isDeducted ?? exemptionDefaultIsDeducted(_reason))
          : null;
      final notes = _managerMode ? _notesController.text : null;
      final res = _isEdit
          ? await _service.update(
              (widget.existing!['ExemptionID'] as num).toInt(),
              employeeId: employeeId,
              exemptionDate: date,
              reasonCode: _reason,
              description: _descriptionController.text,
              isFullDay: _effectiveFullDay,
              hours: _effectiveFullDay ? null : _hours,
              fromTime: _effectiveFullDay ? null : _timeText(_fromTime),
              toTime: _effectiveFullDay ? null : _timeText(_toTime),
              isDeducted: isDeducted,
              notes: notes,
            )
          : await _service.create(
              employeeId: employeeId,
              exemptionDate: date,
              reasonCode: _reason,
              description: _descriptionController.text,
              isFullDay: _effectiveFullDay,
              hours: _effectiveFullDay ? null : _hours,
              fromTime: _effectiveFullDay ? null : _timeText(_fromTime),
              toTime: _effectiveFullDay ? null : _timeText(_toTime),
              isDeducted: isDeducted,
              notes: notes,
            );
      if (!mounted) return;
      _snack(res['message']?.toString() ?? 'تم حفظ الطلب بنجاح');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _snack(String message, {bool error = false}) {
    AppSnackbar.show(
      context,
      message,
      type: AppSnackbar.typeFor(
          error ? (_isDark ? AppColors.errorLight : AppColors.error) : null),
      backgroundColor:
          error ? (_isDark ? AppColors.errorLight : AppColors.error) : null,
    );
  }

  InputDecoration _modernInputDecoration(String label, IconData icon) {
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

  @override
  Widget build(BuildContext context) {
    final bgColor = _isDark ? AppPalette.navyInk : AppPalette.slate100;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bgColor,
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
                  Icons.event_note_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _isEdit ? 'تعديل طلب إذن' : 'طلب إذن',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    const Text(
                      'الأذونات والإجازات',
                      style: TextStyle(fontSize: 11, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: <Widget>[
            Container(
              margin: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm + 2,
                horizontal: AppSpacing.md,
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
              child: Text(
                _statusLabel,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildStickyBottomBar(),
        body: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: <Widget>[
            _buildHeroDashboard(),
            const SizedBox(height: AppSpacing.lg),
            _buildEmployeeCard(),
            const SizedBox(height: AppSpacing.lg),
            _buildTypeCard(),
            const SizedBox(height: AppSpacing.lg),
            _buildDetailsCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroDashboard() {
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
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'نوع الطلب',
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _reason.isEmpty ? 'اختر النوع' : _reason,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                        height: 1.15,
                      ),
                    ),
                    if (_managerMode && _employee != null)
                      Text(
                        _employee!.name,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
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
                    Text(
                      _durationLabel,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'المدة',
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
                    child: _buildGlassPill(
                      icon: Icons.calendar_today_rounded,
                      label: 'تاريخ الطلب',
                      value:
                          '${DateFormat('d MMMM yyyy', 'ar').format(_date)} • ${DateFormat('EEEE', 'ar').format(_date)}',
                      onTap: _pickDate,
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _buildGlassPill(
                      icon: Icons.hourglass_top_rounded,
                      label: 'الحالة',
                      value: _isEdit
                          ? _statusLabel
                          : (_managerMode
                              ? 'يُعتمد عند الحفظ'
                              : 'قيد الاعتماد بعد الإرسال'),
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

  Widget _buildGlassPill({
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
    bool isHighlighted = false,
  }) {
    final content = Container(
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
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.sm),
      child: content,
    );
  }

  Widget _card({required Widget child}) {
    return AppCard(
      color: _isDark ? AppPalette.slate800 : Colors.white,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: child,
    );
  }

  Widget _buildEmployeeCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'الموظف والتاريخ',
            icon: Icons.person_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          if (_managerMode) ...<Widget>[
            if (_employeesLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: AppLoading(),
              )
            else if (_employeesError != null)
              AppError(message: _employeesError!, onRetry: _loadEmployees)
            else
              InkWell(
                onTap: _canChangeEmployee ? _pickEmployee : null,
                borderRadius: AppRadius.all(AppRadius.md),
                child: InputDecorator(
                  decoration: _modernInputDecoration(
                    'الموظف *',
                    Icons.person_rounded,
                  ).copyWith(
                    suffixIcon: _canChangeEmployee
                        ? const Icon(Icons.arrow_drop_down_rounded)
                        : null,
                  ),
                  child: Text(
                    _employee == null
                        ? 'اختر الموظف'
                        : '${_employee!.name}'
                            '${_employee!.department.isNotEmpty ? ' — ${_employee!.department}' : ''}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
          ] else
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.16),
                    borderRadius: AppRadius.all(AppRadius.sm),
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    color: AppColors.goldDark,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _isEdit &&
                                (widget.existing!['EmployeeName']
                                        ?.toString()
                                        .isNotEmpty ??
                                    false)
                            ? widget.existing!['EmployeeName'].toString()
                            : widget.username,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'الطلب لنفسك — لا يمكن الطلب لموظف آخر',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary(_isDark),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.md),
          InkWell(
            onTap: _pickDate,
            borderRadius: AppRadius.all(AppRadius.md),
            child: InputDecorator(
              decoration: _modernInputDecoration(
                'تاريخ الطلب *',
                Icons.calendar_month_rounded,
              ),
              child: Text(
                '${DateFormat('d MMMM yyyy', 'ar').format(_date)} — ${DateFormat('EEEE', 'ar').format(_date)}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'نوع الطلب والمدة',
            icon: Icons.event_note_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final tileWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final type in exemptionReasonSuggestions)
                    SizedBox(
                      width: tileWidth,
                      child: _typeTile(type),
                    ),
                ],
              );
            },
          ),
          if (_reason.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _alertRow(
              exemptionDefaultIsDeducted(_reason)
                  ? Icons.cancel_rounded
                  : Icons.verified_rounded,
              exemptionReasonEffectText(_reason),
              exemptionDefaultIsDeducted(_reason)
                  ? (_isDark ? AppColors.errorLight : AppColors.error)
                  : (_isDark ? AppColors.successLight : AppColors.success),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (_forcedHourly)
            _alertRow(
              Icons.hourglass_top_rounded,
              'هذا النوع بالساعات حتمًا (لا يوم كامل)',
              AppColors.goldDark,
            )
          else
            Row(
              children: <Widget>[
                Expanded(child: _durationButton('يوم كامل', true)),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: _durationButton('بالساعات', false)),
              ],
            ),
          if (!_effectiveFullDay) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(child: _timeField('الساعات من', _fromTime, true)),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: _timeField('الساعات إلى', _toTime, false)),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _alertRow(
              _rangeValid
                  ? Icons.schedule_rounded
                  : Icons.error_outline_rounded,
              _rangeValid
                  ? '$_rangeLabel — المدة $_durationLabel'
                  : 'ساعة النهاية يجب أن تكون بعد ساعة البداية، والمدة بين نصف ساعة و12 ساعة',
              _rangeValid
                  ? AppColors.goldDark
                  : (_isDark ? AppColors.errorLight : AppColors.error),
            ),
          ],
          if (_managerMode) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'يُخصم من الراتب',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'الافتراضي يتبع نوع الطلب — عدّله صراحة عند الحاجة',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary(_isDark),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _isDeducted ?? exemptionDefaultIsDeducted(_reason),
                  onChanged: (v) => setState(() {
                    _isDeducted = v;
                    _deductedTouched = true;
                  }),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _timeField(String label, TimeOfDay time, bool isFrom) {
    return InkWell(
      onTap: () => _pickTime(isFrom: isFrom),
      borderRadius: AppRadius.all(AppRadius.md),
      child: InputDecorator(
        decoration: _modernInputDecoration(
          label,
          isFrom ? Icons.schedule_rounded : Icons.schedule_outlined,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            _timeText(time),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: AppColors.goldDark,
            ),
          ),
        ),
      ),
    );
  }

  Widget _typeTile(String type) {
    final selected = _reason == type;
    return InkWell(
      onTap: () => _onReasonChanged(type),
      borderRadius: AppRadius.all(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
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
          children: <Widget>[
            Icon(
              exemptionReasonIcon(type),
              size: 20,
              color: AppColors.gold,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                type,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: selected
                      ? Colors.white
                      : AppColors.text(_isDark),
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

  Widget _durationButton(String label, bool fullDay) {
    final selected = _effectiveFullDay == fullDay;
    return FilledButton(
      onPressed: () => setState(() => _isFullDay = fullDay),
      style: FilledButton.styleFrom(
        backgroundColor: selected
            ? AppColors.navy
            : (_isDark
                ? Colors.white.withValues(alpha: 0.05)
                : AppPalette.slate100),
        foregroundColor:
            selected ? Colors.white : AppColors.text(_isDark),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.md),
          side: BorderSide(
            color: selected ? AppColors.gold : AppColors.divider(_isDark),
          ),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
      ),
    );
  }

  Widget _alertRow(IconData icon, String text, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.text(_isDark),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'السبب والتفاصيل',
            icon: Icons.notes_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _descriptionController,
            maxLines: 3,
            decoration: _modernInputDecoration(
              'السبب / الوصف',
              Icons.edit_note_rounded,
            ),
          ),
          if (_managerMode) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: _modernInputDecoration(
                'ملاحظات',
                Icons.notes_rounded,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStickyBottomBar() {
    final Widget summary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          _reason.isEmpty
              ? 'طلب إذن جديد'
              : _effectiveFullDay
                  ? '$_reason • $_durationLabel'
                  : '$_reason • $_rangeLabel • $_durationLabel',
          style: TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary(_isDark),
          ),
        ),
        Text(
          DateFormat('d MMMM yyyy', 'ar').format(_date),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: _isDark ? AppColors.gold : AppColors.navy,
          ),
        ),
      ],
    );
    final Widget saveButton = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: _submitting
          ? FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                disabledBackgroundColor: AppColors.gold,
                disabledForegroundColor: AppColors.navy,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.lg),
                ),
              ),
              onPressed: null,
              icon: const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.navy,
                ),
              ),
              label: const Text(
                'جاري الحفظ...',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
              ),
            )
          : GoldButton(
              label: _isEdit
                  ? 'حفظ التعديلات'
                  : (_managerMode ? 'حفظ الطلب' : 'إرسال الطلب'),
              icon: Icons.check_circle_rounded,
              onPressed: _submit,
            ),
    );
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
        child: _largeFont
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  summary,
                  const SizedBox(height: 8),
                  saveButton,
                ],
              )
            : Row(
                children: <Widget>[
                  Expanded(child: summary),
                  const SizedBox(width: 10),
                  saveButton,
                ],
              ),
      ),
    );
  }
}
