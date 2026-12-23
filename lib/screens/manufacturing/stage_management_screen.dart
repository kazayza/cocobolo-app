import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/factory_reports_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'manufacturing_common.dart';
import 'manufacturing_plans_screen.dart';

/// إدارة المراحل — إعدادات المراحل العشر الثابتة كما في بلازور:
/// الحد الأقصى والترتيب والمسؤول الافتراضي ومسؤول الجودة
/// الافتراضي، كلٌّ بحفظه المستقل. لا إضافة ولا حذف ولا إعادة
/// تسمية، والتعديل للأدمن وحده على الشاشة والخادم معًا.
class StageManagementScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const StageManagementScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<StageManagementScreen> createState() => _StageManagementScreenState();
}

class _StageManagementScreenState extends State<StageManagementScreen> {
  final FactoryReportsService _service = FactoryReportsService();
  final PermissionService _perms = PermissionService();

  Map<String, dynamic>? _catalog;
  bool _loading = true;
  String? _error;

  /// مفاتيح الحقول الجاري حفظها: «stageId:field».
  final Set<String> _saving = {};

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  List<Map<String, dynamic>> get _stages => mList(_catalog?['stages']);
  List<Map<String, dynamic>> get _staff => mList(_catalog?['staff']);

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _catalog = mMap(snapshot['catalog']);
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final catalog = await _service.getStageManagement();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (_catalog != null) {
        // فشل تحديث مع بيانات سابقة: يبقى المحتوى ويُعلن عنه.
        setState(() => _loading = false);
        mSnack(
          context,
          'تعذر التحديث — تُعرض آخر بيانات محفوظة',
          error: true,
        );
        return;
      }
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save(
    Map<String, dynamic> stage,
    String field,
    int? value,
  ) async {
    final stageId = mInt(stage['id']);
    final key = '$stageId:$field';
    if (_isDebug || _saving.contains(key)) return;
    final previous = stage[field];
    setState(() {
      _saving.add(key);
      stage[field] = value;
    });
    try {
      final result = await _service.saveStageSetting(stageId, field, value);
      if (!mounted) return;
      mSnack(context, mStr(result['message'], 'تم الحفظ'));
    } catch (e) {
      if (!mounted) return;
      setState(() => stage[field] = previous);
      mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.stageManagement),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'إدارة المراحل',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      body: !_perms.canManageStages && !_isDebug
          ? const AppEmpty(
              message: 'إدارة المراحل لصاحب النظام فقط.',
              hint: 'إعدادات المراحل العشر الثابتة يعدّلها الأدمن وحده',
              icon: Icons.lock_rounded,
            )
          : _loading && _catalog == null
              ? const AppLoading(message: 'جارٍ تحميل إدارة المراحل…')
              : _error != null && _catalog == null
                  ? AppError(message: _error!, onRetry: _load)
                  : RefreshIndicator(
                      color: AppColors.classicGold(isDark),
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        children: _content(context),
                      ),
                    ),
    );
  }

  List<Widget> _content(BuildContext context) {
    final isDark = _isDark;
    final ready = mBool(_catalog?['ready']);
    return [
      mAnchor(
        context,
        icon: Icons.tune_rounded,
        title: 'إدارة المراحل',
        subtitle: 'إعدادات المراحل العشر الثابتة: الحد الأقصى '
            'والترتيب والمسؤول الافتراضي ومسؤول الجودة الافتراضي.',
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: MActionButton(
              label: 'كل الخطط',
              icon: Icons.account_tree_rounded,
              color: AppColors.classicGold(isDark),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ManufacturingPlansScreen(
                    userId: widget.userId,
                    username: widget.username,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: MActionButton(
              label: 'إغلاق',
              icon: Icons.close_rounded,
              color: AppColors.classicText2(isDark),
              onTap: () => Navigator.maybePop(context),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.classicGold(isDark).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: AppColors.classicGold(isDark).withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_rounded,
              color: AppColors.classicGold(isDark),
              size: 20,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'تنزل المرحلة بإعداداتها عند الضغط على «المراحل» '
                'في خطة الإنتاج، ويبقى كل إعداد قابلًا للتغيير في '
                'الخطة نفسها. المراحل عشر ثابتة لا تُضاف ولا '
                'تُحذف ولا تُعاد تسميتها من هنا. الحد الأقصى '
                'مخفي في الخطة، والمدة تنزل فارغة ويكتبها '
                'المسؤول، وتجاوز الحد ينبّه الأدمن دون منع.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.classicText(isDark),
                      height: 1.6,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (_loading) ...[
        LinearProgressIndicator(color: AppColors.classicGold(isDark)),
        const SizedBox(height: 12),
      ],
      if (!ready)
        const AppEmpty(
          message: 'إعدادات المراحل غير مفعّلة بعد.',
          hint: 'يلزم تشغيل سكربت ProductionStageNames.sql مرة واحدة',
          icon: Icons.settings_suggest_rounded,
        )
      else if (_stages.isEmpty)
        const AppEmpty(
          message: 'لا مراحل في القائمة',
          hint: 'المراحل العشر الثابتة تظهر هنا بعد تفعيلها',
          icon: Icons.account_tree_rounded,
        )
      else
        for (var i = 0; i < _stages.length; i++) ...[
          _stageCard(context, _stages[i], i + 1),
          const SizedBox(height: 12),
        ],
    ];
  }

  Widget _stageCard(
    BuildContext context,
    Map<String, dynamic> stage,
    int number,
  ) {
    final isDark = _isDark;
    final name = mStr(stage['name'], 'مرحلة');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: AppColors.navy,
                child: Text(
                  '$number',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppColors.classicText(true),
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  name,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                ),
              ),
              if (name == 'نجارة')
                StatusBadge(
                  label: 'المرحلة الرئيسية',
                  color: AppColors.classicGold(isDark),
                  icon: Icons.star_rounded,
                  small: true,
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _NumberSettingField(
                  key: ValueKey(
                    'standard-${stage['id']}-${stage['standardDays']}',
                  ),
                  label: 'الحد الأقصى للمرحلة (يوم)',
                  hint: 'بالأيام',
                  value: stage['standardDays'] == null
                      ? null
                      : mInt(stage['standardDays']),
                  saving: _saving.contains('${stage['id']}:standardDays'),
                  onSave: (value) => _save(stage, 'standardDays', value),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumberSettingField(
                  key: ValueKey('sort-${stage['id']}-${stage['sortOrder']}'),
                  label: 'الترتيب',
                  hint: 'رقم الترتيب',
                  value: stage['sortOrder'] == null
                      ? null
                      : mInt(stage['sortOrder']),
                  saving: _saving.contains('${stage['id']}:sortOrder'),
                  onSave: (value) => _save(stage, 'sortOrder', value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _EmployeeSettingField(
            label: 'المسؤول الافتراضي',
            emptyLabel: 'بلا مسؤول افتراضي',
            value: stage['defaultResponsibleEmployeeId'] == null
                ? null
                : mInt(stage['defaultResponsibleEmployeeId']),
            staff: _staff,
            saving: _saving
                .contains('${stage['id']}:defaultResponsibleEmployeeId'),
            onSave: (value) =>
                _save(stage, 'defaultResponsibleEmployeeId', value),
          ),
          const SizedBox(height: 12),
          _EmployeeSettingField(
            label: 'مسؤول الجودة الافتراضي',
            emptyLabel: 'بلا مسؤول جودة افتراضي',
            value: stage['defaultQualityEmployeeId'] == null
                ? null
                : mInt(stage['defaultQualityEmployeeId']),
            staff: _staff,
            saving:
                _saving.contains('${stage['id']}:defaultQualityEmployeeId'),
            onSave: (value) =>
                _save(stage, 'defaultQualityEmployeeId', value),
          ),
        ],
      ),
    );
  }
}

/// حقل رقمي بإعداد مرحلة: يحفظ عند الإنهاء أو فقدان التركيز إن
/// تغيّرت القيمة، والفراغ إزالة، كما يحفظ بلازور عند التغيير.
class _NumberSettingField extends StatefulWidget {
  final String label;
  final String hint;
  final int? value;
  final bool saving;
  final ValueChanged<int?> onSave;

  const _NumberSettingField({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.saving,
    required this.onSave,
  });

  @override
  State<_NumberSettingField> createState() => _NumberSettingFieldState();
}

class _NumberSettingFieldState extends State<_NumberSettingField> {
  late final TextEditingController _controller;
  final FocusNode _focus = FocusNode();
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.value == null ? '' : '${widget.value}',
    );
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = null);
      if (widget.value != null) widget.onSave(null);
      return;
    }
    final parsed = int.tryParse(text);
    if (parsed == null || parsed < 0) {
      setState(() => _error = 'رقم صحيح غير سالب');
      return;
    }
    setState(() => _error = null);
    if (parsed != widget.value) widget.onSave(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                maxLines: 2,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ),
            if (widget.saving)
              SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.classicGold(isDark),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _controller,
          focusNode: _focus,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (_) => _commit(),
          style: textTheme.bodyMedium?.copyWith(
            color: AppColors.classicText(isDark),
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicHint(isDark),
              fontSize: 13,
            ),
            errorText: _error,
            filled: true,
            fillColor: AppColors.classicInner(isDark),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(
                color: AppColors.classicGold(isDark).withValues(alpha: 0.7),
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: AppColors.classicError(isDark)),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: AppColors.classicError(isDark)),
            ),
          ),
        ),
      ],
    );
  }
}

/// قائمة مسؤول افتراضي: قيمة حالية غير موجودة في قائمة
/// الإسناد تبقى ظاهرة برقمها حتى لا تنهار الشاشة ولا تُمسح
/// صامتة (حالة موظف بلا حساب مرتبط).
class _EmployeeSettingField extends StatelessWidget {
  final String label;
  final String emptyLabel;
  final int? value;
  final List<Map<String, dynamic>> staff;
  final bool saving;
  final ValueChanged<int?> onSave;

  const _EmployeeSettingField({
    required this.label,
    required this.emptyLabel,
    required this.value,
    required this.staff,
    required this.saving,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final options = <int, String>{
      for (final person in staff)
        mInt(person['employeeId']): mStr(person['label']),
    }..removeWhere((id, label) => id <= 0 || label.isEmpty);
    if (value != null && value! > 0 && !options.containsKey(value)) {
      options[value!] = 'موظف #$value — غير متاح في القائمة';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (saving)
              SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.classicGold(isDark),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int?>(
              value: value,
              isExpanded: true,
              hint: Text(
                emptyLabel,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicHint(isDark),
                  fontSize: 13.5,
                ),
              ),
              icon: Icon(
                Icons.expand_more_rounded,
                color: AppColors.classicGold(isDark),
              ),
              dropdownColor: AppColors.classicCard(isDark),
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
              items: [
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text(emptyLabel),
                ),
                for (final entry in options.entries)
                  DropdownMenuItem<int?>(
                    value: entry.key,
                    child: Text(
                      entry.value,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: saving ? null : onSave,
            ),
          ),
        ),
      ],
    );
  }
}
