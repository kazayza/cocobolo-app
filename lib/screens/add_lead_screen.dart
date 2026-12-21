import 'package:flutter/material.dart';
import '../widgets/app_snackbar.dart';
import '../services/app_colors.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../features/home/widgets/staggered_reveal.dart';
import '../services/app_haptics.dart';
import '../services/design_tokens.dart';
import '../services/leads_service.dart';
import '../widgets/design_kit.dart';
import '../widgets/speech_text_field.dart';

/// ─────────────────────────────────────────────────────────────
/// ➕ إضافة Lead يدوي — مطابق لنموذج بلازور (LeadsCrmCreateDto)
///
/// 📌 إضافة حقل جديد؟ اتبع الخطوات:
///   1) أضف الحقل في السيرفس:  lib/services/leads_service.dart (createLead)
///   2) أضف سطر حقل هنا في المجموعة المناسبة (استخدم _field / _halfField)
///   3) أضف القيمة في دالة _submit → body
/// ─────────────────────────────────────────────────────────────
class AddLeadScreen extends StatefulWidget {
  final int? userId;
  final String? username;

  const AddLeadScreen({super.key, this.userId, this.username});

  @override
  State<AddLeadScreen> createState() => _AddLeadScreenState();
}

class _AddLeadScreenState extends State<AddLeadScreen> {
  // ═══════════════ الحقول (Controllers) ═══════════════
  final _formKey = GlobalKey<FormState>();

  final _fullNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _phone2Ctrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _projectTypeCtrl = TextEditingController();
  final _projectStageCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  final _decisionMakerCtrl = TextEditingController();
  final _nextActionCtrl = TextEditingController();
  final _bestTimeCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  int? _assignedEmployeeId;
  List<dynamic> _employees = [];
  bool _loadingEmployees = true;
  bool _saving = false;

  // ── حقول الفرص البيعية (المصدر + الحملة + المتابعة) ──
  List<Map<String, dynamic>> _sources = [];
  List<Map<String, dynamic>> _adTypes = [];
  Map<String, dynamic>? _selectedSource;
  Map<String, dynamic>? _selectedAdType;
  DateTime? _nextFollowUp;
  final _guidanceCtrl = TextEditingController();

  // ── خيارات النموذج (من جدول الليدز بدون تكرار) ──
  List<String> _projectTypes = [];
  List<String> _cities = [];
  List<String> _bestTimes = [];
  List<String> _nextActions = [];
  Map<String, List<String>> _areasByCity = {};
  List<String> _areaSuggestions = []; // مناطق المدينة المختارة حاليًا
  bool _loadingFormOptions = true;

  @override
  void initState() {
    super.initState();
    _loadEmployees();
    _loadSources();
    _loadAdTypes();
    _loadFormOptions();
  }

  Future<void> _loadFormOptions() async {
    final opts = await LeadsService.getLeadFormOptions();
    if (!mounted) return;
    setState(() {
      _projectTypes = opts.projectTypes;
      _cities = opts.cities;
      _bestTimes = opts.bestTimes;
      _nextActions = opts.nextActions;
      _areasByCity = opts.areasByCity;
      _loadingFormOptions = false;
    });
  }

  /// لما المستخدم يختار مدينة → نجيب مناطقها من الداتا المسجلة
  void _onCityPicked(String city) {
    setState(() {
      _areaSuggestions = _areasByCity[city.trim()] ?? [];
      // لو المنطقة الحالية مش تابعة للمدينة الجديدة → نفضيها
      final current = _areaCtrl.text.trim();
      if (current.isNotEmpty && !_areaSuggestions.contains(current)) {
        _areaCtrl.clear();
      }
    });
  }

  Future<void> _loadSources() async {
    final list = await LeadsService.getSources();
    if (mounted) setState(() => _sources = list);
  }

  Future<void> _loadAdTypes() async {
    final list = await LeadsService.getAdTypes();
    if (mounted) setState(() => _adTypes = list);
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _phoneCtrl.dispose();
    _phone2Ctrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _areaCtrl.dispose();
    _addressCtrl.dispose();
    _projectTypeCtrl.dispose();
    _projectStageCtrl.dispose();
    _budgetCtrl.dispose();
    _decisionMakerCtrl.dispose();
    _nextActionCtrl.dispose();
    _bestTimeCtrl.dispose();
    _notesCtrl.dispose();
    _guidanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    final emps = await LeadsService.getEmployees();
    if (!mounted) return;
    setState(() {
      _employees = emps;
      _loadingEmployees = false;
    });
  }

  String _uname() => widget.username ?? '';

  // ═══════════════ ألوان نص/سطح صريحة (تباين مضمون) ═══════════════
  // سبب اختفاء نص القوائم: أنماط النص كانت بلا لون فترث لون الثيم،
  // بينما الخلفيات مثبّتة يدويًا (أبيض / surfaceContainer*) — أي عدم
  // تطابق بينهما يجعل النص المختار غير مرئي. الحل: كل سطح هنا له لون
  // نص مقترن به صراحة في الوضعين، من غير اعتماد على colorScheme.
  static const _cream = Color(0xFFF1EDE2);
  static const _navyInk = Color(0xFF102139);
  static const _darkSurface = Color(0xFF172B49);

  /// لون النص الأساسي فوق أسطح هذه الشاشة.
  Color _ink(bool isDark) => isDark ? _cream : _navyInk;

  /// لون النص الثانوي (تسميات/تلميحات) — مقروء فوق نفس الأسطح.
  Color _inkSoft(bool isDark) =>
      isDark ? const Color(0xFFC9D2E0) : const Color(0xFF51617A);

  /// خلفية الحقول والقوائم المفتوحة والورقات والحوارات.
  Color _fieldFill(bool isDark) => isDark ? _darkSurface : Colors.white;

  /// حدود الحقول غير المركّزة.
  Color _outline(bool isDark) => isDark
      ? Colors.white.withValues(alpha: 0.18)
      : _navyInk.withValues(alpha: 0.18);

  /// لون الخطأ المقروء فوق سطح الحقل في الوضعين.
  Color _errorInk(bool isDark) =>
      isDark ? const Color(0xFFFF9E8A) : AppColors.error;

  // ═══════════════ الحفظ ═══════════════

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      AppHaptics.selection();
      return;
    }
    if (_saving) return;

    // ── تحقق إجباري: المصدر وتاريخ المتابعة مطلوب ──
    if (_selectedSource == null) {
      AppSnackbar.show(context, '⚠️ مصدر التواصل مطلوب - اختر من قائمة المصادر', type: AppSnackType.warning);
      return;
    }
    if (_nextFollowUp == null) {
      AppSnackbar.show(context, '⚠️ تاريخ المتابعة مطلوب - إجباري', type: AppSnackType.warning);
      return;
    }

    AppHaptics.tap();
    setState(() => _saving = true);
    try {
      final result = await LeadsService.createLead(
        fullName: _fullNameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        phone2: _phone2Ctrl.text.trim(),
        email: _emailCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        area: _areaCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        projectType: _projectTypeCtrl.text.trim(),
        projectStage: _projectStageCtrl.text.trim(),
        budget: _budgetCtrl.text.trim(),
        decisionMaker: _decisionMakerCtrl.text.trim(),
        nextAction: _nextActionCtrl.text.trim(),
        bestTimeToReach: _bestTimeCtrl.text.trim(),
        assignedEmployeeId: _assignedEmployeeId,
        notes: _notesCtrl.text.trim(),
        // المصدر + الحملة + المتابعة - الإرسال الصحيح (sourceId هو المطلوب في API)
        sourceId: _selectedSource?['SourceID'] is int ? _selectedSource!['SourceID'] as int : int.tryParse('${_selectedSource?['SourceID'] ?? ''}'),
        adTypeId: _selectedAdType?['AdTypeID'] is int ? _selectedAdType!['AdTypeID'] as int : int.tryParse('${_selectedAdType?['AdTypeID'] ?? ''}'),
        platform: _selectedSource?['SourceName']?.toString(),
        sourceNameAr: _selectedSource?['SourceNameAr']?.toString(),
        campaignName: _selectedAdType?['AdTypeName']?.toString(),
        adTypeNameAr: _selectedAdType?['AdTypeNameAr']?.toString(),
        guidance: _guidanceCtrl.text.trim(),
        nextFollowUp: _nextFollowUp != null ? _nextFollowUp!.toIso8601String() : null,
        userName: _uname(),
      );

      if (!mounted) return;

      final ok = result['success'] == true;
      AppSnackbar.show(context, ok
                ? '✅ تم إنشاء الـ Lead بنجاح${result['leadId'] != null ? ' — #${result['leadId']}' : ''}'
                : (result['message']?.toString() ?? 'حدث خطأ'), type: AppSnackbar.typeFor(ok ? AppColors.success : AppColors.error), backgroundColor: ok ? AppColors.success : AppColors.error);

      if (ok) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, 'خطأ: $e', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ═══════════════ الواجهة ═══════════════

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    _groupIndex = 0;

    return Scaffold(
      backgroundColor: isDark ? AppColors.navyDark : const Color(0xFFF7F1E5),
      resizeToAvoidBottomInset: true,
      // هيدر مدمج زي تفاصيل الليد: تدرّج كحلي بعرض الشاشة وحواف سفلية
      // دائرية، بدل AppBar المسطّح + بطاقة hero داخل النموذج (مساحة أقل).
      appBar: AppBar(
        toolbarHeight: 74,
        titleSpacing: 8,
        backgroundColor: Colors.transparent,
        foregroundColor: const Color(0xFFF1EDE2),
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        ),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: AppGradients.identityHeader,
            ),
            borderRadius:
                BorderRadius.vertical(bottom: Radius.circular(24)),
          ),
        ),
        leadingWidth: 64,
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: 14),
          child: Center(
            child: IconButton(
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
                      color: AppColors.gold.withValues(alpha: 0.45)),
                ),
              ),
              icon: const Icon(Icons.arrow_forward_rounded, size: 20),
            ),
          ),
        ),
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.45)),
              ),
              child: const Icon(Icons.person_add_alt_1_rounded,
                  color: AppColors.goldLight, size: 20),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'إضافة Lead يدوي',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: Color(0xFFF1EDE2),
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'المطلوب: الاسم والهاتف ومصدر التواصل وتاريخ المتابعة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: Color(0xFFD8DEE9)),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 14),
            child: Center(
              child: IconButton(
                tooltip: 'حفظ',
                onPressed: _saving ? null : _submit,
                style: IconButton.styleFrom(
                  fixedSize: const Size(40, 40),
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  foregroundColor: AppColors.goldLight,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                        color: AppColors.gold.withValues(alpha: 0.45)),
                  ),
                ),
                icon: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.goldLight),
                      )
                    : const Icon(Icons.check_rounded, size: 20),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildActionBar(isDark),
      body: Form(
        key: _formKey,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, 24 + MediaQuery.of(context).viewInsets.bottom),
          children: [

            // ═══ 1) بيانات العميل الأساسية ═══
            _buildGroup(
              isDark,
              icon: Icons.badge_rounded,
              title: 'بيانات العميل',
              color: AppColors.gold,
              children: [
                _field(
                  isDark,
                  icon: Icons.person_rounded,
                  label: 'اسم العميل *',
                  hint: 'الاسم الكامل',
                  controller: _fullNameCtrl,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'الاسم مطلوب' : null,
                ),
                const SizedBox(height: 12),
                // رقم الهاتف الأساسي — سطر كامل + زر واتساب
                _phoneField(
                  isDark,
                  icon: Icons.phone_rounded,
                  label: 'رقم الهاتف *',
                  hint: '01xxxxxxxxx',
                  controller: _phoneCtrl,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'الهاتف مطلوب' : null,
                ),
                const SizedBox(height: 12),
                // الرقم البديل — سطر كامل + زر واتساب
                _phoneField(
                  isDark,
                  icon: Icons.phone_android_rounded,
                  label: 'رقم بديل',
                  hint: 'اختياري',
                  controller: _phone2Ctrl,
                ),
                const SizedBox(height: 12),
                _field(
                  isDark,
                  icon: Icons.email_rounded,
                  label: 'البريد الإلكتروني',
                  hint: 'اختياري',
                  controller: _emailCtrl,
                  keyboard: TextInputType.emailAddress,
                ),
              ],
            ),

            const SizedBox(height: 14),

            // ═══ 2) الموقع ═══
            _buildGroup(
              isDark,
              icon: Icons.location_on_rounded,
              title: 'الموقع',
              color: AppColors.gold,
              children: [
                // المدينة — قائمة من المدن المسجلة + إضافة جديدة
                _suggestField(
                  isDark,
                  controller: _cityCtrl,
                  icon: Icons.location_city_rounded,
                  label: 'المدينة',
                  hint: _loadingFormOptions
                      ? 'جاري تحميل المدن...'
                      : 'اختر أو اكتب المدينة',
                  suggestions: _cities,
                  onPicked: _onCityPicked,
                ),
                const SizedBox(height: 12),
                // المنطقة — مناطق المدينة المختارة (أو كتابة حرة)
                _suggestField(
                  isDark,
                  controller: _areaCtrl,
                  icon: Icons.map_rounded,
                  label: 'المنطقة',
                  hint: _cityCtrl.text.trim().isNotEmpty
                      ? (_areaSuggestions.isEmpty
                          ? 'لا توجد مناطق مسجلة — اكتب منطقة جديدة'
                          : 'اختر أو اكتب المنطقة')
                      : 'اختر المدينة أولاً أو اكتب مباشرة',
                  suggestions: _areaSuggestions,
                ),
                const SizedBox(height: 12),
                _field(
                  isDark,
                  icon: Icons.home_work_rounded,
                  label: 'العنوان',
                  hint: 'اختياري',
                  controller: _addressCtrl,
                ),
              ],
            ),

            const SizedBox(height: 14),

            // ═══ 3) مصدر التواصل (من الفرص البيعية) ═══
            _buildGroup(
              isDark,
              icon: Icons.contact_phone_rounded,
              title: 'مصدر التواصل',
              color: AppColors.gold,
              children: [
                _sourceDropdown(isDark),
                const SizedBox(height: 12),
                _adTypeDropdown(isDark),
                const SizedBox(height: 12),
                _followUpDateBtn(isDark),
              ],
            ),

            const SizedBox(height: 14),

            // ═══ 4) بيانات المشروع ═══
            _buildGroup(
              isDark,
              icon: Icons.shopping_bag_rounded,
              title: 'بيانات المشروع',
              color: AppColors.gold,
              children: [
                // نوع المشروع — قائمة منسدلة + كتابة + إضافة جديدة
                _suggestField(
                  isDark,
                  controller: _projectTypeCtrl,
                  icon: Icons.category_rounded,
                  label: 'نوع المشروع / المنتج',
                  hint: _loadingFormOptions
                      ? 'جاري تحميل الأنواع...'
                      : 'اختر أو اكتب نوع المشروع',
                  suggestions: _projectTypes,
                ),
                const SizedBox(height: 12),
                _field(
                  isDark,
                  icon: Icons.attach_money_rounded,
                  label: 'الميزانية',
                  hint: 'مثال: 2,500,000',
                  controller: _budgetCtrl,
                  keyboard: TextInputType.number,
                ),
                const SizedBox(height: 12),
                _field(
                  isDark,
                  icon: Icons.assignment_rounded,
                  label: 'مرحلة المشروع',
                  hint: 'مثال: بحث / بناء',
                  controller: _projectStageCtrl,
                ),
                const SizedBox(height: 12),
                _field(
                  isDark,
                  icon: Icons.person_outline_rounded,
                  label: 'صاحب القرار',
                  hint: 'اختياري',
                  controller: _decisionMakerCtrl,
                ),
              ],
            ),

            const SizedBox(height: 14),

            // ═══ 5) المتابعة ═══
            _buildGroup(
              isDark,
              icon: Icons.event_available_rounded,
              title: 'المتابعة',
              color: AppColors.gold,
              children: [
                // الإجراء التالي — سطر كامل + قائمة من المسجل
                _suggestField(
                  isDark,
                  controller: _nextActionCtrl,
                  icon: Icons.touch_app_rounded,
                  label: 'الإجراء التالي',
                  hint: _loadingFormOptions
                      ? 'جاري تحميل الإجراءات...'
                      : 'اختر أو اكتب الإجراء التالي',
                  suggestions: _nextActions,
                ),
                const SizedBox(height: 12),
                // أفضل وقت للتواصل — سطر كامل + قائمة من المسجل
                _suggestField(
                  isDark,
                  controller: _bestTimeCtrl,
                  icon: Icons.schedule_rounded,
                  label: 'أفضل وقت للتواصل',
                  hint: _loadingFormOptions
                      ? 'جاري تحميل الأوقات...'
                      : 'اختر أو اكتب أفضل وقت',
                  suggestions: _bestTimes,
                ),
                const SizedBox(height: 12),
                // توجيهات المتابعة (من الفرص البيعية) — بالميكرفون
                SpeechTextField(
                  controller: _guidanceCtrl,
                  label: 'توجيهات المتابعة',
                  hint: 'مثال: أرسل الكتالوج... أو اضغط المايك 🎤',
                  icon: Icons.format_list_bulleted_rounded,
                  maxLines: 3,
                ),
              ],
            ),

            const SizedBox(height: 14),

            // ═══ 7) الموظف المسؤول ═══
            _buildGroup(
              isDark,
              icon: Icons.person_rounded,
              title: 'الموظف المسؤول',
              color: AppColors.gold,
              children: [
                _employeeDropdown(isDark),
              ],
            ),

            const SizedBox(height: 14),

            // ═══ 6) ملاحظات ═══
            _buildGroup(
              isDark,
              icon: Icons.notes_rounded,
              title: 'ملاحظات',
              color: AppColors.gold,
              children: [
                SpeechTextField(
                  controller: _notesCtrl,
                  label: 'ملاحظات',
                  hint: 'أي تفاصيل إضافية... أو اضغط المايك 🎤',
                  icon: Icons.notes_rounded,
                  maxLines: 3,
                ),
              ],
            ),

          ],
        ),
      ),
    );
  }

  // ═══════════════ مكونات مساعدة ═══════════════

  /// شريط إجراءات ثابت أسفل الشاشة: حفظ واضح + إلغاء هادئ.
  /// يبقى فوق الكيبورد (Scaffold يرفعه مع resizeToAvoidBottomInset).
  Widget _buildActionBar(bool isDark) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.navyDark : const Color(0xFFF7F1E5),
          border: Border(
            top: BorderSide(
              color: AppColors.gold.withValues(alpha: 0.35),
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: AppColors.goldLight,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.gold),
                    ),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.goldLight),
                        )
                      : const Icon(Icons.save_rounded, size: 20),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _saving ? 'جاري الحفظ...' : 'حفظ الـ Lead',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 52,
                child: OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () {
                          AppHaptics.selection();
                          Navigator.pop(context);
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        isDark ? AppColors.goldLight : AppColors.navy,
                    side: BorderSide(
                      color: isDark
                          ? AppColors.gold.withValues(alpha: 0.5)
                          : AppColors.navy.withValues(alpha: 0.35),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('إلغاء',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _groupIndex = 0;

  Widget _buildGroup(
    bool isDark, {
    required IconData icon,
    required String title,
    required Color color,
    required List<Widget> children,
  }) {
    return StaggeredReveal(
      index: ++_groupIndex,
      child: AppCard(
      padding: const EdgeInsets.all(14),
      radius: AppRadius.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(title: title, icon: icon, accent: color),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
      ),
    );
  }

  /// حقل نصي كامل العرض
  /// — أضف أي حقل جديد هنا بنسخ سطر واحد
  Widget _field(
    bool isDark, {
    required IconData icon,
    required String label,
    required String hint,
    required TextEditingController controller,
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      style: TextStyle(fontSize: 14, color: _ink(isDark)),
      cursorColor: isDark ? AppColors.goldLight : AppColors.goldDark,
      validator: validator,
      decoration: _inputDecoration(isDark, icon: icon, label: label, hint: hint),
    );
  }

  /// حقل هاتف بسطر كامل + زر واتساب جنبه (يفتح wa.me بالرقم)
  Widget _phoneField(
    bool isDark, {
    required IconData icon,
    required String label,
    required String hint,
    required TextEditingController controller,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.phone,
      style: TextStyle(fontSize: 14, color: _ink(isDark)),
      cursorColor: isDark ? AppColors.goldLight : AppColors.goldDark,
      validator: validator,
      decoration: _inputDecoration(isDark, icon: icon, label: label, hint: hint)
          .copyWith(
        suffixIcon: IconButton(
          tooltip: 'فتح واتساب بهذا الرقم',
          icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 20),
          color: AppColors.whatsapp,
          onPressed: () => _openWhatsApp(controller.text),
        ),
      ),
    );
  }

  /// فتح محادثة واتساب بالرقم (بتحويل 01... → 201... للأرقام المصرية)
  Future<void> _openWhatsApp(String phone) async {
    var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      AppSnackbar.show(context, 'اكتب رقم الهاتف الأول ثم اضغط واتساب');
      return;
    }
    if (digits.startsWith('0')) digits = '2$digits'; // 01x → 201x
    final url = 'https://wa.me/$digits';
    try {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) {
        throw Exception('لا يمكن فتح واتساب');
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, 'تعذر فتح واتساب: $e');
    }
  }

  /// حقل نوع المشروع — كتابة حرة + قائمة منسدلة من جدول الليدز + إضافة قيمة جديدة
  /// حقل مع اقتراحات من جدول الليدز + إضافة قيمة جديدة (نمط موحد)
  /// بيستخدمه: نوع المشروع، المدينة، المنطقة، الإجراء التالي، أفضل وقت
  Widget _suggestField(
    bool isDark, {
    required TextEditingController controller,
    required IconData icon,
    required String label,
    required String hint,
    required List<String> suggestions,
    String? Function(String?)? validator,
    ValueChanged<String>? onPicked,
  }) {
    return TextFormField(
      controller: controller,
      style: TextStyle(fontSize: 14, color: _ink(isDark)),
      cursorColor: isDark ? AppColors.goldLight : AppColors.goldDark,
      validator: validator,
      decoration: _inputDecoration(isDark, icon: icon, label: label, hint: hint)
          .copyWith(
        suffixIcon: IconButton(
          tooltip: 'اختر من القائمة',
          icon: const Icon(Icons.arrow_drop_down_circle_rounded),
          color: isDark ? AppColors.goldLight : AppColors.goldDark,
          onPressed: () => _showSuggestPicker(
            title: label,
            icon: icon,
            suggestions: suggestions,
            current: controller.text,
          ).then((picked) {
            if (picked == null || !mounted) return;
            if (picked == '__ADD__') {
              _askNewValue(label: label, icon: icon).then((newValue) {
                if (newValue != null && newValue.trim().isNotEmpty && mounted) {
                  final v = newValue.trim();
                  setState(() => controller.text = v);
                  onPicked?.call(v);
                }
              });
            } else {
              setState(() => controller.text = picked);
              onPicked?.call(picked);
            }
          }),
        ),
      ),
    );
  }

  /// قائمة منسدلة بالاقتراحات + خيار إضافة جديدة
  Future<String?> _showSuggestPicker({
    required String title,
    required IconData icon,
    required List<String> suggestions,
    required String current,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: _fieldFill(isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(icon,
                      size: 20,
                      color:
                          isDark ? AppColors.goldLight : AppColors.goldDark),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'اختر $title',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _ink(isDark),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: _outline(isDark)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final s in suggestions)
                    Builder(builder: (context) {
                      final selected = s.trim() == current.trim();
                      return ListTile(
                        tileColor: selected
                            ? AppColors.gold
                                .withValues(alpha: isDark ? 0.22 : 0.16)
                            : null,
                        leading: Icon(icon,
                            size: 20,
                            color: isDark
                                ? AppColors.goldLight
                                : AppColors.goldDark),
                        title: Text(s,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w500,
                              color: _ink(isDark),
                            )),
                        trailing: selected
                            ? Icon(Icons.check_rounded,
                                size: 20,
                                color: isDark
                                    ? AppColors.goldLight
                                    : AppColors.goldDark)
                            : null,
                        onTap: () => Navigator.pop(context, s),
                      );
                    }),
                  if (suggestions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'لا توجد قيم مسجلة بعد — أضف أول قيمة من الزر تحت 👇',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _inkSoft(isDark),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  Divider(height: 1, color: _outline(isDark)),
                  ListTile(
                    leading: Icon(Icons.add_circle_rounded,
                        size: 20,
                        color: isDark
                            ? const Color(0xFF8FD694)
                            : AppColors.success),
                    title: Text(
                      'إضافة قيمة جديدة',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? const Color(0xFF8FD694)
                            : AppColors.success,
                      ),
                    ),
                    onTap: () => Navigator.pop(context, '__ADD__'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// حوار كتابة قيمة جديدة (نوع مشروع / مدينة / وقت / إجراء...)
  Future<String?> _askNewValue({
    required String label,
    required IconData icon,
  }) async {
    final ctrl = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _fieldFill(isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(icon,
                size: 20,
                color: isDark ? AppColors.goldLight : AppColors.goldDark),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'إضافة $label جديد',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _ink(isDark)),
              ),
            ),
          ],
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(fontSize: 14, color: _ink(isDark)),
          cursorColor: isDark ? AppColors.goldLight : AppColors.goldDark,
          decoration: InputDecoration(
            hintText: 'اكتب القيمة...',
            hintStyle: TextStyle(fontSize: 12.5, color: _inkSoft(isDark)),
            filled: true,
            fillColor: _fieldFill(isDark),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: _outline(isDark)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: _outline(isDark)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.gold, width: 1.6),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('إلغاء',
                style: TextStyle(color: _inkSoft(isDark))),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navyDark,
            ),
            child: const Text('إضافة',
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navyDark)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return result;
  }


  /// تنسيق موحد لكل الحقول
  InputDecoration _inputDecoration(
    bool isDark, {
    required IconData icon,
    String? label,
    required String hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: TextStyle(
        fontSize: 12,
        color: _inkSoft(isDark),
      ),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: _inkSoft(isDark),
      ),
      floatingLabelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: isDark ? AppColors.goldLight : AppColors.goldDark,
      ),
      prefixIcon: Icon(icon, size: 20,
          color: isDark ? AppColors.goldLight : AppColors.navy),
      filled: true,
      fillColor: _fieldFill(isDark),
      // مساحة أوسع للحقول — أريح للكتابة على الموبايل
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _outline(isDark)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.gold, width: 1.6),
      ),
      errorStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: _errorInk(isDark),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _errorInk(isDark), width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _errorInk(isDark), width: 1.6),
      ),
    );
  }

  // ═══════════════ حقول مصدر التواصل (من الفرص البيعية) ═══════════════

  /// قائمة المصادر — نفس قيم الفرص (ContactSources) مع الأيقونة
  Widget _sourceDropdown(bool isDark) {
    return DropdownButtonFormField<Map<String, dynamic>?>(
      initialValue: _selectedSource,
      isExpanded: true,
      decoration: _inputDecoration(
        isDark,
        icon: Icons.contact_phone_rounded,
        label: 'مصدر التواصل *',
        hint: _sources.isEmpty
            ? 'جاري تحميل المصادر...'
            : 'اختر مصدر التواصل',
      ),
      items: [
        DropdownMenuItem<Map<String, dynamic>?>(
          value: null,
          child: Text('بدون مصدر',
              style: TextStyle(fontSize: 13, color: _ink(isDark))),
        ),
        ..._sources.map((s) => DropdownMenuItem<Map<String, dynamic>?>(
              value: s,
              child: Row(
                children: [
                  Text('${s['SourceIcon'] ?? '📌'}  ',
                      style: TextStyle(fontSize: 14, color: _ink(isDark))),
                  Expanded(
                    child: Text(
                      s['SourceNameAr']?.toString() ??
                          s['SourceName']?.toString() ??
                          '',
                      style: TextStyle(fontSize: 13, color: _ink(isDark)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            )),
      ],
      onChanged: _saving
          ? null
          : (v) { AppHaptics.selection(); setState(() {
                _selectedSource = v;
                // لو المصدر اتغير → نفضي الحملة (كل حملة ليها مصدرها)
                _selectedAdType = null;
              }); },
      // نص المختار داخل الحقل وعناصر القائمة المفتوحة: لون صريح فوق
      // سطح صريح في الوضعين (كانا يرثان لون الثيم فوق سطح آخر).
      style: TextStyle(fontSize: 13.5, color: _ink(isDark)),
      dropdownColor: _fieldFill(isDark),
      iconEnabledColor: isDark ? AppColors.goldLight : AppColors.goldDark,
      iconDisabledColor: _inkSoft(isDark),
      focusColor:
          AppColors.gold.withValues(alpha: isDark ? 0.22 : 0.16),
      borderRadius: BorderRadius.circular(14),
    );
  }

  /// قائمة الحملات الإعلانية — نفس قيم الفرص (AdTypes)
  Widget _adTypeDropdown(bool isDark) {
    return DropdownButtonFormField<Map<String, dynamic>?>(
      initialValue: _selectedAdType,
      isExpanded: true,
      decoration: _inputDecoration(
        isDark,
        icon: Icons.campaign_rounded,
        hint: _adTypes.isEmpty
            ? 'جاري تحميل الحملات...'
            : 'اختر الحملة الإعلانية (اختياري)',
      ),
      items: [
        DropdownMenuItem<Map<String, dynamic>?>(
          value: null,
          child: Text('بدون حملة',
              style: TextStyle(fontSize: 13, color: _ink(isDark))),
        ),
        ..._adTypes.map((a) => DropdownMenuItem<Map<String, dynamic>?>(
              value: a,
              child: Text(
                a['AdTypeNameAr']?.toString() ??
                    a['AdTypeName']?.toString() ??
                    '',
                style: TextStyle(fontSize: 13, color: _ink(isDark)),
                overflow: TextOverflow.ellipsis,
              ),
            )),
      ],
      onChanged: _saving
          ? null
          : (v) { AppHaptics.selection(); setState(() => _selectedAdType = v); },
      // نص المختار داخل الحقل وعناصر القائمة المفتوحة: لون صريح فوق
      // سطح صريح في الوضعين (كانا يرثان لون الثيم فوق سطح آخر).
      style: TextStyle(fontSize: 13.5, color: _ink(isDark)),
      dropdownColor: _fieldFill(isDark),
      iconEnabledColor: isDark ? AppColors.goldLight : AppColors.goldDark,
      iconDisabledColor: _inkSoft(isDark),
      focusColor:
          AppColors.gold.withValues(alpha: isDark ? 0.22 : 0.16),
      borderRadius: BorderRadius.circular(14),
    );
  }

  /// تاريخ المتابعة القادمة — منتَقي تاريخ
  Widget _followUpDateBtn(bool isDark) {
    final hasDate = _nextFollowUp != null;
    return InkWell(
      onTap: _saving ? null : _pickFollowUpDate,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: _fieldFill(isDark),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: hasDate ? AppColors.gold : _outline(isDark),
            width: hasDate ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.event_available_rounded,
                size: 18,
                color: hasDate
                    ? (isDark ? AppColors.goldLight : AppColors.goldDark)
                    : _inkSoft(isDark)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                hasDate
                    ? 'المتابعة القادمة: ${DateFormat('yyyy/MM/dd').format(_nextFollowUp!)}'
                    : 'تاريخ المتابعة القادمة *',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: hasDate ? FontWeight.w800 : FontWeight.w500,
                  color: hasDate ? _ink(isDark) : _inkSoft(isDark),
                ),
              ),
            ),
            if (hasDate)
              InkWell(
                onTap: _saving
                    ? null
                    : () => setState(() => _nextFollowUp = null),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded,
                      size: 16, color: _errorInk(isDark)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFollowUpDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextFollowUp ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
      helpText: 'تاريخ المتابعة القادمة',
      cancelText: 'إلغاء',
      confirmText: 'موافق',
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: isDark
                ? const ColorScheme.dark(
                    primary: AppColors.goldLight,
                    onPrimary: AppColors.navyDark,
                    surface: _darkSurface,
                    onSurface: _cream,
                  )
                : const ColorScheme.light(
                    primary: _navyInk,
                    onPrimary: _cream,
                    surface: Colors.white,
                    onSurface: _navyInk,
                  ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _nextFollowUp = picked);
    }
  }

  Widget _employeeDropdown(bool isDark) {
    return DropdownButtonFormField<int?>(
      initialValue: _assignedEmployeeId,
      isExpanded: true,
      decoration: _inputDecoration(
        isDark,
        icon: Icons.person_rounded,
        hint: _loadingEmployees ? 'جاري تحميل الموظفين...' : 'اختر الموظف المسؤول (اختياري)',
      ),
      items: [
        DropdownMenuItem<int?>(
          value: null,
          child: Text('بدون إسناد',
              style: TextStyle(fontSize: 13, color: _ink(isDark))),
        ),
        ..._employees.map((e) {
          final id = (e['EmployeeID'] ?? e['employeeId'] ?? e['EmployeeId']);
          final name = (e['FullName'] ?? e['fullName'] ?? 'موظف').toString();
          return DropdownMenuItem<int?>(
            value: id is num ? id.toInt() : int.tryParse(id.toString()),
            child: Text(name,
                style: TextStyle(fontSize: 13, color: _ink(isDark)),
                overflow: TextOverflow.ellipsis),
          );
        }),
      ],
      onChanged: _saving
          ? null
          : (v) { AppHaptics.selection(); setState(() => _assignedEmployeeId = v); },
      // نص المختار داخل الحقل وعناصر القائمة المفتوحة: لون صريح فوق
      // سطح صريح في الوضعين (كانا يرثان لون الثيم فوق سطح آخر).
      style: TextStyle(fontSize: 13.5, color: _ink(isDark)),
      dropdownColor: _fieldFill(isDark),
      iconEnabledColor: isDark ? AppColors.goldLight : AppColors.goldDark,
      iconDisabledColor: _inkSoft(isDark),
      focusColor:
          AppColors.gold.withValues(alpha: isDark ? 0.22 : 0.16),
      borderRadius: BorderRadius.circular(14),
    );
  }
}