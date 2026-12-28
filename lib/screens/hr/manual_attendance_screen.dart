import 'package:flutter/material.dart';
import '../../widgets/app_snackbar.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/attendance_admin_service.dart';
import '../../services/design_tokens.dart';
import '../../services/theme_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/employee_picker.dart';
import '../../widgets/identity_dialog.dart';
import 'attendance_status.dart';

/// الحضور اليدوي اليومي — مرآة نموذج بلازور ManualDailyAttendancePage:
/// اختيار التاريخ والموظف ثم «تحميل السجل» ضمنيًا عند أي تغيير،
/// فإما سجل قائم يُعبَّأ في المحرر أو سجل جديد؛ حالات بلازور الثماني
/// بقيمها المخزنة، وأوقات معطّلة لحالات اللاوقت، وسبب إدخال/تعديل
/// إلزامي، ومعاينة حية للحالة النهائية والساعات والتأخير والخروج
/// المبكر على نافذة الشيفت المحسومة من الخادم، وحفظ = إدراج/تحديث،
/// وحذف عند تحميل سجل، وقائمة سجلات اليوم تُحمّل صفوفها في المحرر.
/// كل وحدات التحكم ملك حالة هذه الشاشة وتُحرَّر في dispose الخاصة
/// بها، وكل فشل ظاهر برسالة الخادم — لا ابتلاع صامت.
///
/// التصميم بلغة «طلب إذن» المرجع المعتمد من أحمد (2026-12-28):
/// شريط نافي بأيقونة ذهبية وكبسولة ذهبية، هيرو متدرج بقيمة ذهبية
/// كبيرة وصندوق زجاجي وحبوب زجاجية، كروت بيضاء بأقسام وبلاطات
/// حالة مختارها نافي بحد ذهبي وعلامة، مدخلات slate بتركيز ذهبي،
/// شريط سفلي أبيض بزر حفظ ذهبي.
class ManualAttendanceScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? initialEmployeeId;
  final DateTime? initialDate;

  const ManualAttendanceScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialEmployeeId,
    this.initialDate,
  });

  @override
  State<ManualAttendanceScreen> createState() =>
      _ManualAttendanceScreenState();
}

class _ManualAttendanceScreenState extends State<ManualAttendanceScreen> {
  final AttendanceAdminService _service = AttendanceAdminService();
  final TextEditingController _timeInController = TextEditingController();
  final TextEditingController _timeOutController = TextEditingController();
  final TextEditingController _reasonController = TextEditingController();

  late DateTime _date;
  EmployeeOption? _employee;
  List<EmployeeOption> _employeeOptions = [];
  bool _employeesLoading = false;
  String? _employeesError;

  bool _loadingRecord = false;
  String? _recordError;
  Map<String, dynamic>? _employeeInfo;
  Map<String, dynamic>? _loadedRecord;
  String _shiftStart = '08:00';
  String _shiftEnd = '17:00';

  String _status = 'حاضر';
  bool _saving = false;
  bool _deleting = false;

  List<Map<String, dynamic>> _dayRows = [];
  bool _dayLoading = false;
  String? _dayError;

  bool get _isDark => ThemeService().isDarkMode;
  bool get _noTime => !attendanceStatusNeedsTime(_status);
  int? get _loadedId =>
      (_loadedRecord?['AttendanceID'] as num?)?.toInt();
  String get _dateStr => DateFormat('yyyy-MM-dd').format(_date);
  String? get _biometricCode =>
      _employeeInfo?['BiometricCode']?.toString() ??
      _loadedRecord?['BiometricCode']?.toString();

  bool get _canSave =>
      !_saving &&
      !_deleting &&
      _employee != null &&
      _reasonController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _date = widget.initialDate ?? DateTime(now.year, now.month, now.day);
    _loadEmployees();
    _loadDay();
    final initialId = widget.initialEmployeeId;
    if (initialId != null) {
      _loadRecord(initialId, _date);
    }
  }

  @override
  void dispose() {
    _timeInController.dispose();
    _timeOutController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  // ── التحميل ──────────────────────────────────────────────────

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
        // موظف مثبّت من سياق خارجي ولم يصل سجله بعد: أكمل الاسم
        // من قائمة المنتقي متى توفر دون مساس بسجل محمّل
        final current = _employee;
        if (current != null && current.name.isEmpty) {
          for (final o in options) {
            if (o.id == current.id) _employee = o;
          }
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _employeesError = 'فشل تحميل قائمة الموظفين';
        _employeesLoading = false;
      });
    }
  }

  /// تحميل سجل (موظف، يوم) إلى المحرر — قلب سير عمل بلازور:
  /// سجل قائم يُعبّأ (الأوقات والحالة) أو غيابه = سجل جديد،
  /// والسبب يبدأ فارغًا دائمًا كما يفرغه بلازور عند كل تحميل.
  Future<void> _loadRecord(int employeeId, DateTime date) async {
    setState(() {
      _loadingRecord = true;
      _recordError = null;
    });
    try {
      final data = await _service.getManualRecord(
        employeeId,
        DateFormat('yyyy-MM-dd').format(date),
      );
      if (!mounted) return;
      final employee =
          data['employee'] is Map
              ? Map<String, dynamic>.from(data['employee'] as Map)
              : null;
      final record =
          data['record'] is Map
              ? Map<String, dynamic>.from(data['record'] as Map)
              : null;
      final shift =
          data['shift'] is Map
              ? Map<String, dynamic>.from(data['shift'] as Map)
              : null;
      setState(() {
        _employeeInfo = employee;
        if (employee != null) {
          _employee = EmployeeOption(
            id: employeeId,
            name: employee['FullName']?.toString() ?? _employee?.name ?? '',
            department: employee['Department']?.toString() ?? '',
          );
        }
        if (shift != null) {
          _shiftStart =
              attendanceNormalizeTime(shift['StartTime']) ?? _shiftStart;
          _shiftEnd = attendanceNormalizeTime(shift['EndTime']) ?? _shiftEnd;
        }
        _loadedRecord = record;
        if (record != null) {
          final stored = record['Status']?.toString().trim() ?? '';
          _status = stored.isEmpty ? 'حاضر' : stored;
          _timeInController.text =
              attendanceNormalizeTime(record['TimeIn']) ?? '';
          _timeOutController.text =
              attendanceNormalizeTime(record['TimeOut']) ?? '';
        } else {
          _status = 'حاضر';
          _timeInController.clear();
          _timeOutController.clear();
        }
        _reasonController.clear();
        _loadingRecord = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _recordError = e.message;
        _loadingRecord = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _recordError = 'فشل الاتصال بالخادم عند تحميل السجل';
        _loadingRecord = false;
      });
    }
  }

  Future<void> _loadDay() async {
    setState(() {
      _dayLoading = true;
      _dayError = null;
    });
    try {
      final rows = await _service.getManualDay(_dateStr);
      if (!mounted) return;
      setState(() {
        _dayRows = rows;
        _dayLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _dayError = e.message;
        _dayLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _dayError = 'فشل الاتصال بالخادم عند جلب سجلات اليوم';
        _dayLoading = false;
      });
    }
  }

  // ── التفاعلات ────────────────────────────────────────────────

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() => _date = picked);
    _loadDay();
    final emp = _employee;
    if (emp != null) _loadRecord(emp.id, picked);
  }

  Future<void> _pickEmployee() async {
    final picked = await showEmployeePickerSheet(
      context,
      employees: _employeeOptions,
      title: 'اختيار الموظف',
    );
    if (picked == null) return;
    setState(() => _employee = picked);
    _loadRecord(picked.id, _date);
  }

  void _resetEditor() {
    setState(() {
      _employee = null;
      _employeeInfo = null;
      _loadedRecord = null;
      _recordError = null;
      _status = 'حاضر';
      _shiftStart = '08:00';
      _shiftEnd = '17:00';
      _timeInController.clear();
      _timeOutController.clear();
      _reasonController.clear();
    });
  }

  void _snack(String message, {bool error = false}) {
    AppSnackbar.show(context, message, type: AppSnackbar.typeFor(error ? (_isDark ? AppColors.errorLight : AppColors.error) : null), backgroundColor: error ? (_isDark ? AppColors.errorLight : AppColors.error) : null);
  }

  /// وقت من حقل نصي: فارغ = null، وصيغة غير صالحة ترفع رسالة عربية.
  String? _fieldTime(TextEditingController c, String label) {
    final raw = c.text.trim();
    if (raw.isEmpty) return null;
    final minutes = attendanceParseMinutes(raw);
    if (minutes == null) {
      throw FormatException('صيغة $label غير صحيحة — استخدم HH:mm');
    }
    return attendanceFormatMinutes(minutes);
  }

  Future<void> _save() async {
    final emp = _employee;
    if (emp == null) {
      _snack('اختر الموظف أولًا', error: true);
      return;
    }
    final reason = _reasonController.text.trim();
    if (reason.isEmpty) {
      _snack('سبب الإدخال / التعديل إلزامي', error: true);
      return;
    }
    final String? timeIn;
    final String? timeOut;
    try {
      timeIn = _noTime ? null : _fieldTime(_timeInController, 'وقت الحضور');
      timeOut =
          _noTime ? null : _fieldTime(_timeOutController, 'وقت الانصراف');
    } on FormatException catch (e) {
      _snack(e.message, error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final Map<String, dynamic> res;
      final loadedId = _loadedId;
      if (loadedId != null) {
        res = await _service.updateManual(
          loadedId,
          timeIn: timeIn,
          timeOut: timeOut,
          status: _status,
          editReason: reason,
        );
      } else {
        res = await _service.createManual(
          employeeId: emp.id,
          logDate: _dateStr,
          timeIn: timeIn,
          timeOut: timeOut,
          status: _status,
          editReason: reason,
        );
      }
      if (!mounted) return;
      _snack(res['message']?.toString() ?? 'تم حفظ السجل بنجاح');
      await Future.wait([_loadRecord(emp.id, _date), _loadDay()]);
    } on ApiException catch (e) {
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final loadedId = _loadedId;
    if (loadedId == null || _deleting) return;
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.delete_rounded,
      title: 'حذف سجل الحضور',
      message:
          'سيُحذف سجل حضور ${_employee?.name ?? ''} بتاريخ '
          '${DateFormat('d MMMM yyyy', 'ar').format(_date)} نهائيًا.',
      confirmLabel: 'حذف',
      danger: true,
    );
    if (!confirmed) return;
    setState(() => _deleting = true);
    try {
      final message = await _service.deleteManual(loadedId);
      if (!mounted) return;
      _snack(message);
      final emp = _employee;
      setState(() {
        _loadedRecord = null;
        _status = 'حاضر';
        _timeInController.clear();
        _timeOutController.clear();
        _reasonController.clear();
      });
      await _loadDay();
      if (emp != null) await _loadRecord(emp.id, _date);
    } on ApiException catch (e) {
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _loadDayRow(Map<String, dynamic> row) {
    final employeeId = (row['EmployeeID'] as num?)?.toInt();
    if (employeeId == null) {
      _snack('هذا السجل غير مرتبط بموظف معروف', error: true);
      return;
    }
    setState(() {
      _employee = EmployeeOption(
        id: employeeId,
        name: row['EmployeeName']?.toString() ?? '',
        department: row['Department']?.toString() ?? '',
      );
    });
    _loadRecord(employeeId, _date);
  }

  // ── المعاينة الحية ───────────────────────────────────────────

  /// (الحالة النهائية، ساعات العمل، التأخير، الخروج المبكر) محسوبة
  /// من الحقول الحالية على نافذة الشيفت المحمّلة — قاعدة الليل:
  /// انصراف قبل الحضور يعني يومًا تاليًا (+24 ساعة).
  (String, String, String, String) _preview() {
    if (_noTime) {
      return (attendanceStatusLabel(_status), '—', '0 دقيقة', '0 دقيقة');
    }
    final inMin = attendanceParseMinutes(_timeInController.text);
    final outMin = attendanceParseMinutes(_timeOutController.text);
    final shiftStart = attendanceParseMinutes(_shiftStart) ?? 480;
    final shiftEnd = attendanceParseMinutes(_shiftEnd) ?? 1020;
    if (inMin == null) {
      return ('—', '—', '0 دقيقة', '0 دقيقة');
    }
    final late = inMin > shiftStart ? inMin - shiftStart : 0;
    var early = 0;
    String hours = '—';
    if (outMin != null) {
      var effectiveOut = outMin;
      if (effectiveOut < inMin) effectiveOut += 1440;
      hours = '${((effectiveOut - inMin) / 60).toStringAsFixed(2)} ساعة';
      final effectiveShiftEnd = shiftEnd < shiftStart ? shiftEnd + 1440 : shiftEnd;
      final outOnShiftDay = outMin < inMin ? outMin + 1440 : outMin;
      early =
          outOnShiftDay < effectiveShiftEnd
              ? effectiveShiftEnd - outOnShiftDay
              : 0;
    }
    final status =
        late > 0
            ? 'متأخر'
            : early > 0
            ? 'خروج مبكر'
            : 'حاضر';
    return (
      attendanceStatusLabel(status),
      hours,
      '$late دقيقة',
      '$early دقيقة',
    );
  }

  // ── البناء — لغة «طلب إذن» المرجع المعتمد 2026-12-28 ─────────

  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;

  String get _arabicDate =>
      '${DateFormat('d MMMM yyyy', 'ar').format(_date)} • '
      '${DateFormat('EEEE', 'ar').format(_date)}';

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
      disabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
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

  @override
  Widget build(BuildContext context) {
    final isExisting = _loadedRecord != null;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'rpt_empAttendance'),
        backgroundColor:
            _isDark ? AppPalette.navyInk : AppPalette.slate100,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          leading: const AppDrawerMenuButton(color: Colors.white),
          title: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: AppRadius.all(AppRadius.xs),
                ),
                child: const Icon(
                  Icons.edit_calendar_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'الحضور اليدوي اليومي',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'الموارد البشرية',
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
                isExisting ? 'سجل قائم' : 'سجل جديد',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildBottomBar(),
        body: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: <Widget>[
            _buildHero(),
            const SizedBox(height: AppSpacing.lg),
            _buildSelectorCard(),
            const SizedBox(height: AppSpacing.lg),
            _buildEditorCard(),
            const SizedBox(height: AppSpacing.lg),
            _buildDayCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildHero() {
    final isExisting = _loadedRecord != null;
    final dayCount =
        (_dayLoading || _dayError != null) ? '—' : '${_dayRows.length}';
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
                      'حالة الحضور',
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      attendanceStatusLabel(_status),
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      _employee == null
                          ? 'إدخال أو تعديل سجل حضور موظف في يوم محدد'
                          : _employee!.name,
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
                      dayCount,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'سجلات اليوم',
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
                      label: 'تاريخ اليوم',
                      value: _arabicDate,
                      onTap: _pickDate,
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _buildGlassPill(
                      icon: Icons.schedule_rounded,
                      label: 'الشيفت',
                      value: '$_shiftStart – $_shiftEnd',
                      isHighlighted: true,
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _buildGlassPill(
                      icon: isExisting
                          ? Icons.check_circle_rounded
                          : Icons.add_circle_rounded,
                      label: 'نوع السجل',
                      value: isExisting ? 'سجل قائم' : 'سجل جديد',
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _buildGlassPill(
                      icon: Icons.fingerprint_rounded,
                      label: 'كود البصمة',
                      value: (_biometricCode != null &&
                              _biometricCode!.isNotEmpty)
                          ? _biometricCode!
                          : 'غير محدد',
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

  Widget _alertRow(IconData icon, String text, Color color,
      {Widget? trailing}) {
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
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _buildSelectorCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'الموظف والتاريخ',
            icon: Icons.person_search_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          InkWell(
            onTap: _pickDate,
            borderRadius: AppRadius.all(AppRadius.md),
            child: InputDecorator(
              decoration: _modernInputDecoration(
                'التاريخ *',
                Icons.calendar_month_rounded,
              ).copyWith(
                suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
              ),
              child: Text(
                _arabicDate,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_employeesLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: AppLoading(),
            )
          else if (_employeesError != null)
            AppError(message: _employeesError!, onRetry: _loadEmployees)
          else
            InkWell(
              onTap: _pickEmployee,
              borderRadius: AppRadius.all(AppRadius.md),
              child: InputDecorator(
                decoration: _modernInputDecoration(
                  'الموظف *',
                  Icons.person_rounded,
                ).copyWith(
                  suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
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
          if (_loadingRecord) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            const AppLoading(message: 'جارٍ تحميل السجل...'),
          ],
          if (_recordError != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _alertRow(
              Icons.error_outline_rounded,
              _recordError!,
              _isDark ? AppColors.errorLight : AppColors.error,
              trailing: TextButton(
                onPressed: _employee == null
                    ? null
                    : () => _loadRecord(_employee!.id, _date),
                child: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
          if (_employee != null && !_loadingRecord) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _alertRow(
              Icons.fingerprint_rounded,
              _biometricCode != null && _biometricCode!.isNotEmpty
                  ? 'كود البصمة: $_biometricCode'
                  : 'لا يوجد كود بصمة لهذا الموظف — لا يمكن حفظ السجل',
              _biometricCode != null && _biometricCode!.isNotEmpty
                  ? AppColors.goldDark
                  : (_isDark ? AppColors.warningLight : AppColors.warning),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEditorCard() {
    // قيمة مخزنة خارج قائمة الإدخال (مثل «عطلة أسبوعية») تبقى
    // بلاطة ظاهرة مختارة حتى لا تختفي من المحرر
    final defs = <AttendanceStatusDef>[
      ...attendanceStatuses,
      if (!attendanceStatuses.any((d) => d.value == _status))
        AttendanceStatusDef(_status, attendanceStatusLabel(_status)),
    ];
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'بيانات الحضور',
            icon: Icons.fact_check_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'حالة الحضور *',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.text(_isDark),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final tileWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final def in defs)
                    SizedBox(
                      width: tileWidth,
                      child: _statusTile(def),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: StatusBadge(
              label: attendanceStatusLabel(_status),
              color: attendanceStatusColor(_status, _isDark),
              icon: attendanceStatusIcon(_status),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_largeFont) ...<Widget>[
            _timeField(
              label: 'وقت الحضور',
              icon: Icons.login_rounded,
              controller: _timeInController,
              enabled: !_noTime,
            ),
            const SizedBox(height: AppSpacing.md),
            _timeField(
              label: 'وقت الانصراف',
              icon: Icons.logout_rounded,
              controller: _timeOutController,
              enabled: !_noTime,
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: _timeField(
                    label: 'وقت الحضور',
                    icon: Icons.login_rounded,
                    controller: _timeInController,
                    enabled: !_noTime,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _timeField(
                    label: 'وقت الانصراف',
                    icon: Icons.logout_rounded,
                    controller: _timeOutController,
                    enabled: !_noTime,
                  ),
                ),
              ],
            ),
          if (_noTime) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            _alertRow(
              Icons.info_outline_rounded,
              'الحالة الحالية لا تحتاج إلى إدخال وقت حضور أو انصراف',
              AppColors.goldDark,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _reasonController,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            decoration: _modernInputDecoration(
              'سبب الإدخال / التعديل *',
              Icons.edit_note_rounded,
            ).copyWith(
              hintText: 'اشرح سبب الإدخال اليدوي أو التعديل...',
              hintStyle: TextStyle(
                fontSize: 12,
                color: AppColors.textHint(_isDark),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _buildPreview(),
        ],
      ),
    );
  }

  Widget _statusTile(AttendanceStatusDef def) {
    final selected = _status == def.value;
    return InkWell(
      onTap: () => setState(() => _status = def.value),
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
              attendanceStatusIcon(def.value),
              size: 20,
              color: AppColors.gold,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                def.label,
                style: TextStyle(
                  fontSize: 13.5,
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

  Widget _timeField({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required bool enabled,
  }) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.datetime,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w900,
        color: enabled
            ? AppColors.goldDark
            : AppColors.textHint(_isDark),
      ),
      onChanged: (_) => setState(() {}),
      decoration: _modernInputDecoration(label, icon).copyWith(
        hintText: 'HH:mm',
        hintStyle: TextStyle(
          fontSize: 13,
          color: AppColors.textHint(_isDark),
        ),
        suffixIcon: IconButton(
          icon: const Icon(Icons.schedule_rounded, size: 19),
          onPressed: enabled ? () => _pickTime(controller) : null,
          tooltip: 'اختيار الوقت',
        ),
      ),
    );
  }

  Future<void> _pickTime(TextEditingController controller) async {
    final current = attendanceParseMinutes(controller.text);
    final picked = await showTimePicker(
      context: context,
      initialTime:
          current == null
              ? const TimeOfDay(hour: 8, minute: 0)
              : TimeOfDay(hour: current ~/ 60, minute: current % 60),
      builder:
          (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
    );
    if (picked != null) {
      setState(() {
        controller.text = attendanceFormatMinutes(
          picked.hour * 60 + picked.minute,
        );
      });
    }
  }

  Widget _infoCell(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary(_isDark),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: AppColors.text(_isDark),
          ),
        ),
      ],
    );
  }

  Widget _buildPreview() {
    final (status, hours, late, early) = _preview();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color:
            _isDark ? Colors.white.withValues(alpha: 0.03) : AppPalette.slate50,
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.visibility_rounded,
                size: 16,
                color: AppColors.goldDark,
              ),
              const SizedBox(width: 6),
              Text(
                'معاينة النتيجة',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text(_isDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: _infoCell('الحالة النهائية', status)),
              Expanded(child: _infoCell('ساعات العمل', hours)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: _infoCell('التأخير المتوقع', late)),
              Expanded(child: _infoCell('الخروج المبكر المتوقع', early)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDayCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppSectionHeader(
            title: 'سجلات اليوم',
            subtitle: _arabicDate,
            icon: Icons.list_alt_rounded,
            trailing: IconButton(
              onPressed: _dayLoading ? null : _loadDay,
              icon: const Icon(Icons.refresh_rounded, size: 19),
              tooltip: 'تحديث',
            ),
          ),
          const SizedBox(height: 10),
          if (_dayLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: AppLoading(),
            )
          else if (_dayError != null)
            AppError(message: _dayError!, onRetry: _loadDay)
          else if (_dayRows.isEmpty)
            _alertRow(
              Icons.event_busy_rounded,
              'لا توجد سجلات يدوية في هذا اليوم',
              AppColors.goldDark,
            )
          else
            Column(
              children: <Widget>[
                for (var i = 0; i < _dayRows.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: AppSpacing.sm),
                  _buildDayRow(_dayRows[i]),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildDayRow(Map<String, dynamic> row) {
    final status = row['Status']?.toString() ?? '';
    final isLoaded =
        _loadedId != null &&
        (row['AttendanceID'] as num?)?.toInt() == _loadedId;
    final name = row['EmployeeName']?.toString() ?? '—';
    final department = row['Department']?.toString() ?? '';
    final biometric = row['BiometricCode']?.toString() ?? '';
    final timeIn = attendanceNormalizeTime(row['TimeIn']);
    final timeOut = attendanceNormalizeTime(row['TimeOut']);
    return InkWell(
      onTap: () => _loadDayRow(row),
      borderRadius: AppRadius.all(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: isLoaded
              ? AppColors.gold.withValues(alpha: 0.10)
              : (_isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : AppPalette.slate50),
          borderRadius: AppRadius.all(AppRadius.md),
          border: Border.all(
            color: isLoaded ? AppColors.gold : AppColors.divider(_isDark),
            width: isLoaded ? 1.4 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.navy,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    name.isNotEmpty ? name[0] : '—',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: AppColors.gold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text(_isDark),
                        ),
                      ),
                      if (department.isNotEmpty)
                        Text(
                          department,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary(_isDark),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(
                  label: attendanceStatusLabel(status),
                  color: attendanceStatusColor(status, _isDark),
                  icon: attendanceStatusIcon(status),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: _infoCell('الحضور', timeIn ?? '—'),
                ),
                Expanded(
                  child: _infoCell('الانصراف', timeOut ?? '—'),
                ),
                if (biometric.isNotEmpty)
                  Expanded(
                    child: _infoCell('كود البصمة', biometric),
                  ),
              ],
            ),
            if (isLoaded) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: AppColors.goldDark,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'مفتوح في المحرر',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text(_isDark),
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

  Widget _buildBottomBar() {
    final Widget summary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          _employee == null
              ? 'اختر الموظف لحفظ السجل'
              : '${_employee!.name} • ${attendanceStatusLabel(_status)}',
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
      child: _saving
          ? FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                disabledBackgroundColor: AppColors.gold,
                disabledForegroundColor: AppColors.navy,
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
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
              label: 'حفظ السجل',
              icon: Icons.save_rounded,
              onPressed: _canSave ? _save : null,
            ),
    );
    final Widget newButton = OutlinedButton.icon(
      onPressed: _saving || _deleting ? null : _resetEditor,
      style: OutlinedButton.styleFrom(
        foregroundColor: _isDark ? Colors.white : AppColors.navy,
        side: BorderSide(
          color: _isDark
              ? Colors.white.withValues(alpha: 0.55)
              : AppColors.navy,
        ),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.lg),
        ),
      ),
      icon: const Icon(Icons.add_circle_rounded, size: 18),
      label: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'سجل جديد',
          maxLines: 1,
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
    );
    final Widget? deleteButton = _loadedRecord == null
        ? null
        : OutlinedButton.icon(
            onPressed: _saving || _deleting ? null : _delete,
            style: OutlinedButton.styleFrom(
              foregroundColor:
                  _isDark ? AppColors.errorLight : AppColors.error,
              side: BorderSide(
                color: _isDark ? AppColors.errorLight : AppColors.error,
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.all(AppRadius.lg),
              ),
            ),
            icon: _deleting
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color:
                          _isDark ? AppColors.errorLight : AppColors.error,
                    ),
                  )
                : const Icon(Icons.delete_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'حذف السجل الحالي',
                maxLines: 1,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ),
          );
    final Widget buttons = _largeFont
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              saveButton,
              const SizedBox(height: AppSpacing.sm),
              newButton,
              if (deleteButton != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                deleteButton,
              ],
            ],
          )
        : Row(
            children: <Widget>[
              Expanded(flex: 3, child: saveButton),
              const SizedBox(width: AppSpacing.sm),
              Expanded(flex: 2, child: newButton),
              if (deleteButton != null) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                Expanded(flex: 2, child: deleteButton),
              ],
            ],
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            summary,
            const SizedBox(height: AppSpacing.sm),
            buttons,
          ],
        ),
      ),
    );
  }
}
