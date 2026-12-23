import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/hr_parity_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/design_kit.dart';
import 'hr_common.dart';

/// معالجة البصمة — مرآة BiometricImportPage في الويب: استيراد ملف
/// بصمات مع خياري المعالجة بعد الاستيراد والتغطية اليومية،
/// ومعاينة فترة قبل تشغيلها، وتأكيد صريح عند وجود مسير رواتب.
class BiometricProcessingScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// بيانات معاينة جاهزة للاختبارات البصرية — بلا شبكة عند تمريرها.
  final Map<String, dynamic>? previewData;

  const BiometricProcessingScreen({
    super.key,
    required this.userId,
    required this.username,
    this.previewData,
  });

  @override
  State<BiometricProcessingScreen> createState() =>
      _BiometricProcessingScreenState();
}

class _BiometricProcessingScreenState
    extends State<BiometricProcessingScreen> {
  final HrParityService _service = HrParityService();
  final TextEditingController _specificCodeCtrl = TextEditingController();
  final TextEditingController _employeeIdCtrl = TextEditingController();

  String? _filePath;
  String? _fileName;
  bool _processAfterImport = true;
  bool _generateDailyCoverage = false;
  bool _includeManual = false;
  bool _busy = false;

  DateTime _from = DateTime.now();
  DateTime _to = DateTime.now();

  Map<String, dynamic>? _importResult;
  Map<String, dynamic>? _preview;
  Map<String, dynamic>? _processResult;

  bool get _isDark => hrIsDark();

  @override
  void initState() {
    super.initState();
    final preview = widget.previewData;
    if (preview != null) {
      _importResult = preview['importResult'] as Map<String, dynamic>?;
      _preview = preview['preview'] as Map<String, dynamic>?;
      _processResult = preview['processResult'] as Map<String, dynamic>?;
      _fileName = preview['fileName']?.toString();
    }
  }

  @override
  void dispose() {
    _specificCodeCtrl.dispose();
    _employeeIdCtrl.dispose();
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

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'csv', 'txt'],
    );
    final file = result?.files.single;
    if (file == null) return;
    if (file.path == null) {
      _snack('تعذر الوصول إلى مسار الملف المختار', error: true);
      return;
    }
    if (file.size > 10 * 1024 * 1024) {
      _snack('حجم الملف يتجاوز الحد المسموح به وهو 10 ميجابايت',
          error: true);
      return;
    }
    setState(() {
      _filePath = file.path;
      _fileName = file.name;
      _importResult = null;
    });
  }

  Future<void> _downloadTemplate() async {
    setState(() => _busy = true);
    try {
      await _service.downloadAndShareExcel(
        path: '/api/attendance/biometric/template',
        fileName: 'biometric_import_template.xlsx',
        shareText: 'قالب استيراد البصمة',
      );
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    if (_filePath == null || _fileName == null) {
      _snack('اختر ملف البصمة أولًا', error: true);
      return;
    }
    final specific = int.tryParse(_specificCodeCtrl.text.trim());
    setState(() => _busy = true);
    try {
      final result = await _service.importBiometricFile(
        filePath: _filePath!,
        fileName: _fileName!,
        specificBiometricCode: specific != null && specific > 0
            ? specific
            : null,
        processAfterImport: _processAfterImport,
        generateDailyCoverage: _generateDailyCoverage,
      );
      if (!mounted) return;
      setState(() => _importResult = result);
      _snack('تم استيراد ${hrInt(result['importedCount'])} سجل بصمة');
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int? get _employeeId {
    final value = int.tryParse(_employeeIdCtrl.text.trim());
    return value != null && value > 0 ? value : null;
  }

  Future<void> _runPreview() async {
    setState(() => _busy = true);
    try {
      final preview = await _service.previewBiometricProcess(
        from: hrApiDate(_from),
        to: hrApiDate(_to),
        employeeId: _employeeId,
      );
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _processResult = null;
      });
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runProcess({bool payrollConfirmed = false}) async {
    setState(() => _busy = true);
    try {
      final result = await _service.processBiometric(
        from: hrApiDate(_from),
        to: hrApiDate(_to),
        employeeId: _employeeId,
        includeManual: _includeManual,
        payrollConfirmed: payrollConfirmed,
      );
      if (!mounted) return;
      setState(() => _processResult = result);
      if (result['needsPayrollConfirmation'] == true &&
          !payrollConfirmed) {
        await _confirmPayrollMonth(result);
      } else {
        _snack(hrStr(result['message'], 'اكتملت المعالجة'));
      }
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmPayrollMonth(Map<String, dynamic> result) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.classicCard(_isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        title: Text(
          'يوجد مسير رواتب في هذه الفترة',
          style: hrText(_isDark,
              size: AppType.title, weight: FontWeight.w800),
        ),
        content: Text(
          '${hrStr(result['message'])}\n\nجداول الرواتب لن تتغير، '
          'لكن سجلات الحضور ستُحدَّث. هل تريد المتابعة؟',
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
            child: const Text('متابعة المعالجة'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _runProcess(payrollConfirmed: true);
    }
  }

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = picked;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked;
        if (_from.isAfter(_to)) _from = _to;
      }
      _preview = null;
      _processResult = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.biometricProcessing),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: hrAppBar(
        context,
        title: 'معالجة البصمة',
        route: FormNames.biometricProcessing,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.lg,
          AppSpacing.page,
          AppSpacing.xxl,
        ),
        children: [
          hrAnchor(
            isDark,
            title: 'استيراد ومعالجة البصمة',
            subtitle: 'استيراد بصمات الجهاز ثم تحويلها إلى سجلات حضور',
            icon: Icons.fingerprint_rounded,
          ),
          const SizedBox(height: AppSpacing.lg),
          _buildImportCard(isDark),
          const SizedBox(height: AppSpacing.lg),
          _buildProcessCard(isDark),
        ],
      ),
    );
  }

  Widget _buildImportCard(bool isDark) {
    return hrCard(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'استيراد ملف بصمة',
            style: hrText(isDark,
                size: AppType.title, weight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'الملف بصيغة Excel أو CSV أو نصي، حتى 10 ميجابايت، '
            'بأعمدة كود البصمة والتاريخ والوقت. ملف موظف واحد '
            'بعمودي التاريخ والوقت يحتاج تحديد كود بصمته.',
            style: hrCaption(isDark),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: hrSecondaryButton(
                  isDark,
                  label: _fileName == null ? 'اختيار ملف' : 'تغيير الملف',
                  icon: Icons.upload_file_rounded,
                  onPressed: _busy ? null : _pickFile,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: hrSecondaryButton(
                  isDark,
                  label: 'تنزيل القالب',
                  icon: Icons.download_rounded,
                  onPressed: _busy ? null : _downloadTemplate,
                ),
              ),
            ],
          ),
          if (_fileName != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Icon(Icons.description_rounded,
                    size: 18, color: AppColors.classicGold(isDark)),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    _fileName!,
                    style: hrText(isDark, weight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _specificCodeCtrl,
            keyboardType: TextInputType.number,
            style: hrText(isDark),
            decoration: _inputDecoration(
              isDark,
              label: 'كود بصمة موظف محدد (اختياري)',
              hint: 'اتركه فارغًا لملف جميع الموظفين',
              icon: Icons.badge_rounded,
            ),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('معالجة بعد الاستيراد', style: hrText(isDark)),
            subtitle: Text(
              'تحويل البصمات المستوردة إلى سجلات حضور فورًا',
              style: hrCaption(isDark),
            ),
            value: _processAfterImport,
            onChanged: _busy
                ? null
                : (v) => setState(() => _processAfterImport = v),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('تغطية يومية كاملة', style: hrText(isDark)),
            subtitle: Text(
              'إنشاء سجلات غياب وراحة وإجازة لجميع الموظفين في '
              'أيام الاستيراد، لا لأصحاب البصمات فقط',
              style: hrCaption(isDark),
            ),
            value: _generateDailyCoverage,
            onChanged: _busy || !_processAfterImport
                ? null
                : (v) => setState(() => _generateDailyCoverage = v),
          ),
          if (_generateDailyCoverage) ...[
            hrNotice(
              isDark,
              warning: true,
              icon: Icons.warning_amber_rounded,
              text: 'تنبيه: التغطية الكاملة تنشئ سجل غياب لكل موظف '
                  'بلا بصمة في أيام الملف. استخدمها فقط عند استيراد '
                  'ملف يوم كامل لجميع الموظفين.',
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          SizedBox(
            width: double.infinity,
            child: hrPrimaryButton(
              isDark,
              label: 'استيراد الملف',
              icon: Icons.file_upload_rounded,
              busy: _busy,
              onPressed: _import,
            ),
          ),
          if (_importResult != null) ...[
            const SizedBox(height: AppSpacing.lg),
            _buildImportResult(isDark, _importResult!),
          ],
        ],
      ),
    );
  }

  Widget _buildImportResult(bool isDark, Map<String, dynamic> result) {
    final errors = (result['errors'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    final warnings = (result['warnings'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'نتيجة الاستيراد',
          style:
              hrText(isDark, size: AppType.title, weight: FontWeight.w800),
        ),
        const SizedBox(height: AppSpacing.md),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.35,
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          children: [
            hrStatTile(isDark,
                label: 'صفوف الملف',
                value: '${hrInt(result['totalRows'])}',
                icon: Icons.table_rows_rounded),
            hrStatTile(isDark,
                label: 'تم استيرادها',
                value: '${hrInt(result['importedCount'])}',
                icon: Icons.check_circle_rounded,
                color: AppColors.classicSuccess(isDark)),
            hrStatTile(isDark,
                label: 'تم تجاهلها (مكررة)',
                value: '${hrInt(result['skippedCount'])}',
                icon: Icons.content_copy_rounded,
                color: AppColors.classicWarning(isDark)),
            hrStatTile(isDark,
                label: 'أخطاء',
                value: '${hrInt(result['errorCount'])}',
                icon: Icons.error_rounded,
                color: AppColors.classicError(isDark)),
          ],
        ),
        for (final warning in warnings) ...[
          const SizedBox(height: AppSpacing.sm),
          hrNotice(isDark, warning: true, text: warning),
        ],
        for (final error in errors) ...[
          const SizedBox(height: AppSpacing.sm),
          hrNotice(
            isDark,
            warning: true,
            icon: Icons.error_outline_rounded,
            text: error,
          ),
        ],
      ],
    );
  }

  Widget _buildProcessCard(bool isDark) {
    final dateFormat = DateFormat('yyyy/MM/dd');
    return hrCard(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'معالجة فترة',
            style: hrText(isDark,
                size: AppType.title, weight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'إعادة بناء سجلات الحضور من البصمات المخزنة لفترة '
            'حتى 31 يومًا. أول بصمة دخول وآخرها خروج، والسجل '
            'المعدَّل يدويًا لا يُستبدل إلا باختيار ذلك صراحة.',
            style: hrCaption(isDark),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _dateButton(
                  isDark,
                  label: 'من تاريخ',
                  value: dateFormat.format(_from),
                  onTap: () => _pickDate(true),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _dateButton(
                  isDark,
                  label: 'إلى تاريخ',
                  value: dateFormat.format(_to),
                  onTap: () => _pickDate(false),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _employeeIdCtrl,
            keyboardType: TextInputType.number,
            style: hrText(isDark),
            decoration: _inputDecoration(
              isDark,
              label: 'رقم موظف محدد (اختياري)',
              hint: 'اتركه فارغًا لمعالجة جميع الموظفين',
              icon: Icons.person_search_rounded,
            ),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('شمول السجلات المعدَّلة يدويًا',
                style: hrText(isDark)),
            subtitle: Text(
              'استبدال تعديلات الإنسان بنتيجة البصمة',
              style: hrCaption(isDark),
            ),
            value: _includeManual,
            onChanged:
                _busy ? null : (v) => setState(() => _includeManual = v),
          ),
          Row(
            children: [
              Expanded(
                child: hrSecondaryButton(
                  isDark,
                  label: 'معاينة المعالجة',
                  icon: Icons.visibility_rounded,
                  onPressed: _busy ? null : _runPreview,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: hrPrimaryButton(
                  isDark,
                  label: 'تشغيل المعالجة',
                  icon: Icons.play_arrow_rounded,
                  busy: _busy,
                  onPressed: () => _runProcess(),
                ),
              ),
            ],
          ),
          if (_preview != null) ...[
            const SizedBox(height: AppSpacing.lg),
            _buildPreview(isDark, _preview!),
          ],
          if (_processResult != null) ...[
            const SizedBox(height: AppSpacing.lg),
            _buildProcessResult(isDark, _processResult!),
          ],
        ],
      ),
    );
  }

  Widget _buildPreview(bool isDark, Map<String, dynamic> preview) {
    final locked = (preview['lockedPayrollMonths'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'معاينة المعالجة',
          style:
              hrText(isDark, size: AppType.title, weight: FontWeight.w800),
        ),
        const SizedBox(height: AppSpacing.md),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.35,
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          children: [
            hrStatTile(isDark,
                label: 'عدد الأيام',
                value: '${hrInt(preview['dayCount'])}',
                icon: Icons.calendar_month_rounded),
            hrStatTile(isDark,
                label: 'عدد الموظفين',
                value: '${hrInt(preview['employeeCount'])}',
                icon: Icons.people_rounded),
          ],
        ),
        if (hrStr(preview['employeeName']).isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text('الموظف: ${hrStr(preview['employeeName'])}',
              style: hrText(isDark, weight: FontWeight.w700)),
        ],
        const SizedBox(height: AppSpacing.sm),
        hrNotice(
          isDark,
          warning: locked.isNotEmpty,
          icon: locked.isNotEmpty
              ? Icons.warning_amber_rounded
              : Icons.info_outline_rounded,
          text: hrStr(preview['message']),
        ),
      ],
    );
  }

  Widget _buildProcessResult(bool isDark, Map<String, dynamic> result) {
    final totals = result['totals'] is Map
        ? Map<String, dynamic>.from(result['totals'] as Map)
        : <String, dynamic>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'نتيجة المعالجة',
          style:
              hrText(isDark, size: AppType.title, weight: FontWeight.w800),
        ),
        const SizedBox(height: AppSpacing.md),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.35,
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          children: [
            hrStatTile(isDark,
                label: 'حُدّثت من البصمة',
                value: '${hrInt(totals['punchUpdated'])}',
                icon: Icons.fingerprint_rounded),
            hrStatTile(isDark,
                label: 'سجلات جديدة',
                value: '${hrInt(totals['coverageCreated'])}',
                icon: Icons.add_circle_rounded),
            hrStatTile(isDark,
                label: 'سجلات محدَّثة',
                value: '${hrInt(totals['coverageUpdated'])}',
                icon: Icons.update_rounded),
            hrStatTile(isDark,
                label: 'تعديلات يدوية متخطاة',
                value: '${hrInt(totals['manualSkipped'])}',
                icon: Icons.edit_note_rounded,
                color: AppColors.classicWarning(isDark)),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        hrNotice(
          isDark,
          warning: result['needsPayrollConfirmation'] == true,
          text: hrStr(result['message']),
        ),
      ],
    );
  }

  Widget _dateButton(
    bool isDark, {
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: _busy ? null : onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.classicBorder(isDark)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: hrCaption(isDark)),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Icon(Icons.calendar_today_rounded,
                    size: 17, color: AppColors.classicGold(isDark)),
                const SizedBox(width: AppSpacing.sm),
                Text(value,
                    style: hrText(isDark, weight: FontWeight.w800)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    bool isDark, {
    required String label,
    required String hint,
    required IconData icon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: AppColors.classicBorder(isDark)),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: hrCaption(isDark),
      hintStyle: hrCaption(isDark),
      prefixIcon: Icon(icon, color: AppColors.classicGold(isDark)),
      filled: true,
      fillColor: AppColors.classicInner(isDark),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: AppColors.classicGold(isDark)),
      ),
    );
  }
}
