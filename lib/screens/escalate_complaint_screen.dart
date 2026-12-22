import 'package:flutter/material.dart';

import '../widgets/app_snackbar.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/complaints_service.dart';
import '../services/design_tokens.dart';
import '../services/theme_service.dart';
import '../widgets/design_kit.dart';
import '../features/home/widgets/staggered_reveal.dart';
import '../services/employee_service.dart';
import '../models/employee_model.dart';
import '../services/permission_service.dart';

/// تصعيد شكوى — نفس معاملة أوراق التفاصيل: رأس كحلي متدرج، خلفية
/// عاجي، كروت بيضاء، بحث في قائمة المدراء، وشريط حفظ ثابت فوق
/// الكيبورد. فلتر المسميات والصلاحية والتحققات وجسم الحفظ كما كانت
/// حرفيًا، والخط من إعدادات المستخدم.
class EscalateComplaintScreen extends StatefulWidget {
  final int complaintId;

  const EscalateComplaintScreen({super.key, required this.complaintId});

  @override
  State<EscalateComplaintScreen> createState() =>
      _EscalateComplaintScreenState();
}

class _EscalateComplaintScreenState extends State<EscalateComplaintScreen> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  final _searchController = TextEditingController();
  String _query = '';

  int? _selectedEmployeeId;
  List<EmployeeModel> _managers = [];
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadManagers();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadManagers() async {
    try {
      final employeeService = EmployeeService();
      // جلب المدراء (الموظفين المناسبين للتصعيد)
      final employees = await employeeService.getActiveEmployees();
      if (!mounted) return;

      setState(() {
        // فلترة: ناخد المديرين أو أي تصنيف مناسب
        _managers = employees.where((e) {
          // مثلاً: المديرين أو الـ CEOs
          return e.jobTitle?.contains('مدير') == true ||
              e.jobTitle?.contains('CEO') == true ||
              e.jobTitle?.contains('Chairman') == true;
        }).toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (mounted) {
        AppSnackbar.show(
          context,
          'فشل تحميل قائمة المدراء: $e',
          type: AppSnackType.error,
        );
      }
    }
  }

  Future<void> _escalate() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedEmployeeId == null) {
      AppSnackbar.show(
        context,
        'يجب اختيار الموظف المراد التصعيد إليه',
        type: AppSnackType.error,
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final success = await ComplaintsService.escalateComplaint(
        complaintId: widget.complaintId,
        escalatedTo: _selectedEmployeeId!,
        reason: _reasonController.text.trim(),
      );
      if (!success) {
        if (mounted) {
          AppSnackbar.show(
            context,
            'فشل تصعيد الشكوى',
            type: AppSnackType.error,
          );
        }
        return;
      }

      if (mounted) {
        Navigator.pop(context, true); // رجع بنجاح
        AppSnackbar.show(
          context,
          'تم تصعيد الشكوى بنجاح',
          type: AppSnackType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(
          context,
          'فشل تصعيد الشكوى: $e',
          type: AppSnackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService().isDarkMode;
    final permissionService = PermissionService();

    // التحقق من الصلاحية — كما كان، بلا بوابات جديدة
    if (!permissionService.canEscalateComplaint) {
      return Scaffold(
        backgroundColor: AppColors.classicBg(isDark),
        body: Column(
          children: [
            _buildHeader(isDark),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_rounded,
                        size: 48,
                        color: AppColors.classicHint(isDark),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'لا تملك صلاحية التصعيد',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      body: Column(
        children: [
          StaggeredReveal(index: 0, child: _buildHeader(isDark)),
          Expanded(
            child: _isLoading
                ? const AppLoading()
                : Form(
                    key: _formKey,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      children: [
                        StaggeredReveal(
                          index: 1,
                          child: _buildManagersCard(isDark),
                        ),
                        const SizedBox(height: 14),
                        StaggeredReveal(
                          index: 2,
                          child: _buildReasonCard(isDark),
                        ),
                        const SizedBox(height: 14),
                        StaggeredReveal(index: 3, child: _buildWarning(isDark)),
                      ],
                    ),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: _isLoading ? null : _buildSaveBar(isDark),
    );
  }

  Widget _buildHeader(bool isDark) {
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
            Row(
              children: [
                IconButton(
                  tooltip: 'رجوع',
                  onPressed: () {
                    AppHaptics.tap();
                    Navigator.pop(context);
                  },
                  style: IconButton.styleFrom(
                    fixedSize: const Size(40, 40),
                    backgroundColor: Colors.white.withValues(alpha: 0.12),
                    foregroundColor: const Color(0xFFF1EDE2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'تصعيد شكوى',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: Color(0xFFF1EDE2),
                    ),
                  ),
                ),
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.tag_rounded,
                        color: AppColors.goldLight,
                        size: 13,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${widget.complaintId}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFF1EDE2),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.gold, width: 2.5),
                  ),
                  child: const Icon(
                    Icons.arrow_upward_rounded,
                    color: AppColors.goldLight,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'اختر المدير واكتب سبب التصعيد',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    bool isDark, {
    String? hint,
    IconData? icon,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: icon == null
          ? null
          : Icon(icon, color: AppColors.classicText2(isDark), size: 20),
      hintStyle: TextStyle(color: AppColors.classicHint(isDark)),
      filled: true,
      fillColor: AppColors.classicInner(isDark)
          .withValues(alpha: isDark ? 0.55 : 0.65),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.classicBorder(isDark)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.classicBorder(isDark)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.classicGold(isDark)),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.classicError(isDark)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.classicError(isDark)),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'))
      ..removeWhere((p) => p.isEmpty);
    if (parts.isEmpty) return '؟';
    if (parts.length == 1) return String.fromCharCode(parts.first.runes.first);
    return '${String.fromCharCode(parts[0].runes.first)}${String.fromCharCode(parts[1].runes.first)}';
  }

  Widget _buildManagersCard(bool isDark) {
    final query = _query.trim();
    final visible = _managers.where((e) {
      if (query.isEmpty) return true;
      return e.fullName.contains(query) || (e.jobTitle ?? '').contains(query);
    }).toList();

    return AppCard(
      color: AppColors.classicCard(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: 'التصعيد إلى',
            icon: Icons.person_rounded,
            accent: AppStatus.editPending,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            style: TextStyle(color: AppColors.classicText(isDark)),
            decoration: _inputDecoration(
              isDark,
              hint: 'بحث في المدراء...',
              icon: Icons.search_rounded,
            ),
          ),
          const SizedBox(height: 12),
          FormField<int>(
            initialValue: _selectedEmployeeId,
            validator: (value) {
              if (value == null) {
                return 'يجب اختيار الموظف';
              }
              return null;
            },
            builder: (field) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_managers.isEmpty)
                    _emptyText(isDark, 'لا يوجد مدراء متاحون')
                  else if (visible.isEmpty)
                    _emptyText(isDark, 'لا نتائج مطابقة للبحث')
                  else
                    for (final emp in visible) ...[
                      _managerTile(isDark, emp, field),
                      const SizedBox(height: 8),
                    ],
                  if (field.hasError) ...[
                    const SizedBox(height: 4),
                    Text(
                      field.errorText!,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.classicError(isDark),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _emptyText(bool isDark, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: Text(
          text,
          style: TextStyle(color: AppColors.classicHint(isDark)),
        ),
      ),
    );
  }

  Widget _managerTile(
    bool isDark,
    EmployeeModel emp,
    FormFieldState<int> field,
  ) {
    final selected = _selectedEmployeeId == emp.employeeId;
    return InkWell(
      onTap: () {
        AppHaptics.selection();
        setState(() => _selectedEmployeeId = emp.employeeId);
        field.didChange(emp.employeeId);
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppStatus.editPending.withValues(alpha: isDark ? 0.18 : 0.10)
              : AppColors.classicInner(isDark)
                    .withValues(alpha: isDark ? 0.40 : 0.50),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppStatus.editPending.withValues(alpha: 0.55)
                : AppColors.classicBorder(isDark),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppStatus.editPending.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppStatus.editPending.withValues(alpha: 0.40),
                ),
              ),
              child: Center(
                child: Text(
                  _initials(emp.fullName),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: AppStatus.editPending,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    emp.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                  if ((emp.jobTitle ?? '').trim().isNotEmpty)
                    Text(
                      emp.jobTitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.classicText2(isDark),
                      ),
                    ),
                ],
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                color: AppStatus.editPending,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildReasonCard(bool isDark) {
    return AppCard(
      color: AppColors.classicCard(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: 'سبب التصعيد',
            icon: Icons.notes_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _reasonController,
            maxLines: 4,
            style: TextStyle(color: AppColors.classicText(isDark)),
            decoration: _inputDecoration(
              isDark,
              hint: 'اكتب سبب التصعيد بالتفصيل...',
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'سبب التصعيد مطلوب';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWarning(bool isDark) {
    final color = AppColors.classicWarning(isDark);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: AppStatus.overdue),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'بعد التصعيد، ستكون الشكوى في حالة "مصعدة" ولن يتمكن الموظف الحالي من تعديلها.',
              style: TextStyle(
                color: AppStatus.overdue,
                height: 1.6,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // شريط حفظ ثابت فوق الكيبورد — نفس سلوك زر التحميل الأصلي
  // (معطّل أثناء الحفظ مع مؤشر)، بخط إعدادات المستخدم.
  Widget _buildSaveBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        border: Border(
          top: BorderSide(color: AppColors.gold.withValues(alpha: 0.35)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton.icon(
            onPressed: _isSaving
                ? null
                : () {
                    AppHaptics.tap();
                    _escalate();
                  },
            icon: _isSaving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.arrow_upward_rounded, size: 20),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'تصعيد الشكوى',
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppStatus.editPending,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
