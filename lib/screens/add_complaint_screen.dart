import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/complaint_model.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/complaints_service.dart';
import '../services/design_tokens.dart';
import '../services/theme_service.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/design_kit.dart';

/// إضافة/تعديل شكوى — هوية «الكلاسي الهادئ»: هيدر كحلي مدمج متدرج
/// بخط ذهبي، أقسام مجمعة في كروت بيضاء، قوائم ببحث، وشريط حفظ/إلغاء
/// ثابت أسفل الشاشة فوق الكيبورد. الحقول والتحقق وجسم الحفظ كما هي.
class AddComplaintScreen extends StatefulWidget {
  final int userId;
  final String username;
  final ComplaintModel? complaint; // لو موجود يبقى تعديل

  const AddComplaintScreen({
    super.key,
    required this.userId,
    required this.username,
    this.complaint,
  });

  @override
  State<AddComplaintScreen> createState() => _AddComplaintScreenState();
}

class _AddComplaintScreenState extends State<AddComplaintScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  bool _isLoadingTypes = true;

  // Controllers
  final _subjectController = TextEditingController();
  final _detailsController = TextEditingController();
  final _clientSearchController = TextEditingController();

  // القيم المختارة
  int? _selectedPartyId;
  String? _selectedPartyName;
  int? _selectedTypeId;
  int _selectedPriority = 3; // متوسطة افتراضي
  int _selectedStatus = 1; // جديدة افتراضي
  DateTime _complaintDate = DateTime.now();

  // البيانات
  List<ComplaintTypeModel> _complaintTypes = [];

  // هل هو تعديل؟
  bool get _isEditing => widget.complaint != null;

  @override
  void initState() {
    super.initState();
    _loadComplaintTypes();

    // لو تعديل، نملأ البيانات
    if (_isEditing) {
      _fillEditData();
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _detailsController.dispose();
    _clientSearchController.dispose();
    super.dispose();
  }

  // ===================================
  // ملء بيانات التعديل
  // ===================================
  void _fillEditData() {
    final c = widget.complaint!;
    _selectedPartyId = c.partyId;
    _selectedPartyName = c.clientName;
    _selectedTypeId = c.typeId;
    _selectedPriority = c.priority;
    _selectedStatus = c.status;
    _subjectController.text = c.subject;
    _detailsController.text = c.details;
    if (c.complaintDate != null) {
      _complaintDate = c.complaintDate!;
    }
  }

  // ===================================
  // تحميل أنواع الشكاوى
  // ===================================
  Future<void> _loadComplaintTypes() async {
    try {
      final types = await ComplaintsService.getComplaintTypes();
      if (!mounted) return;
      setState(() {
        _complaintTypes = types;
        _isLoadingTypes = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingTypes = false);
      _showError('فشل في تحميل أنواع الشكاوى');
    }
  }

  // ===================================
  // حفظ الشكوى
  // ===================================
  Future<void> _saveComplaint() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedPartyId == null) {
      _showError('يرجى اختيار العميل');
      return;
    }

    if (_selectedTypeId == null) {
      _showError('يرجى اختيار نوع الشكوى');
      return;
    }

    AppHaptics.tap();
    setState(() => _isLoading = true);

    try {
      if (_isEditing) {
        // تعديل
        await ComplaintsService.updateComplaint(widget.complaint!.complaintId, {
          'typeId': _selectedTypeId,
          'subject': _subjectController.text.trim(),
          'details': _detailsController.text.trim(),
          'priority': _selectedPriority,
          'status': _selectedStatus,
          'complaintDate': _complaintDate.toIso8601String(),
        });
        _showSuccess('تم تعديل الشكوى بنجاح');
      } else {
        // إضافة
        await ComplaintsService.createComplaint(
          partyId: _selectedPartyId!,
          typeId: _selectedTypeId!,
          subject: _subjectController.text.trim(),
          details: _detailsController.text.trim(),
          priority: _selectedPriority,
          status: _selectedStatus,
          complaintDate: _complaintDate,
          createdBy: widget.username,
        );
        _showSuccess('تم إضافة الشكوى بنجاح');
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      _showError(_isEditing ? 'فشل في تعديل الشكوى' : 'فشل في إضافة الشكوى');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService().isDarkMode;

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.classicBg(isDark),
        body: Column(
          children: [
            _buildHeader(isDark),
            Expanded(
              child: _isLoadingTypes ? const AppLoading() : _buildBody(isDark),
            ),
          ],
        ),
        bottomNavigationBar: _isLoadingTypes ? null : _buildBottomBar(isDark),
      ),
    );
  }

  // ===================================
  // الهيدر الكحلي المدمج المتدرج بخط ذهبي
  // ===================================
  Widget _buildHeader(bool isDark) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 14, 16),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'إغلاق',
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () {
                      AppHaptics.tap();
                      Navigator.pop(context);
                    },
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEditing ? 'تعديل الشكوى' : 'شكوى جديدة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          _isEditing
                              ? 'عدّل بيانات الشكوى ثم احفظ'
                              : 'املأ البيانات وسجّل الشكوى',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.65),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Icon(
                      Icons.support_agent_rounded,
                      size: 20,
                      color: AppColors.goldLight,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 28,
              right: 28,
              bottom: 0,
              child: Container(
                height: 2,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===================================
  // شريط حفظ/إلغاء ثابت فوق الكيبورد
  // ===================================
  Widget _buildBottomBar(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        border: Border(top: BorderSide(color: AppColors.classicBorder(isDark))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.07),
            blurRadius: 14,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isLoading
                      ? null
                      : () {
                          AppHaptics.tap();
                          Navigator.pop(context);
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.classicText(isDark),
                    side: BorderSide(color: AppColors.classicBorder(isDark)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'إلغاء',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveComplaint,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.navy,
                    disabledBackgroundColor: AppColors.gold.withValues(
                      alpha: 0.55,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.navy,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _isEditing
                                  ? Icons.save_rounded
                                  : Icons.add_rounded,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _isEditing ? 'حفظ التعديلات' : 'إضافة الشكوى',
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===================================
  // Body — أقسام مجمعة
  // ===================================
  Widget _buildBody(bool isDark) {
    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionCard(
              isDark,
              icon: Icons.person_outline_rounded,
              title: 'العميل ونوع الشكوى',
              children: [
                _buildClientSelector(isDark),
                const SizedBox(height: 16),
                _buildTypeSelector(isDark),
              ],
            ),
            const SizedBox(height: 14),
            _sectionCard(
              isDark,
              icon: Icons.description_outlined,
              title: 'تفاصيل الشكوى',
              children: [
                _buildSubjectField(isDark),
                const SizedBox(height: 16),
                _buildDetailsField(isDark),
              ],
            ),
            const SizedBox(height: 14),
            _sectionCard(
              isDark,
              icon: Icons.flag_outlined,
              title: _isEditing
                  ? 'الأولوية والتاريخ والحالة'
                  : 'الأولوية والتاريخ',
              children: [
                _buildPrioritySelector(isDark),
                const SizedBox(height: 16),
                _buildDateSelector(isDark),
                // الحالة (فقط في التعديل)
                if (_isEditing) ...[
                  const SizedBox(height: 16),
                  _buildStatusSelector(isDark),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(
    bool isDark, {
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.classicBorder(isDark)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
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
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.13),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 17,
                  color: AppColors.classicGold(isDark),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w900,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(
    bool isDark, {
    required String hint,
    IconData? prefixIcon,
  }) {
    OutlineInputBorder border(Color color, [double width = 1]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        fontSize: 13.5,
        color: AppColors.classicHint(isDark),
      ),
      prefixIcon: prefixIcon == null
          ? null
          : Icon(prefixIcon, color: AppColors.classicGold(isDark)),
      filled: true,
      fillColor: AppColors.classicInner(isDark).withValues(alpha: 0.55),
      border: border(AppColors.classicBorder(isDark)),
      enabledBorder: border(AppColors.classicBorder(isDark)),
      focusedBorder: border(AppColors.gold, 1.6),
      errorBorder: border(AppColors.classicError(isDark)),
      focusedErrorBorder: border(AppColors.classicError(isDark), 1.6),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  }

  Widget _pickerField(
    bool isDark, {
    required IconData icon,
    required String text,
    required bool hasValue,
    required VoidCallback? onTap,
    IconData trailingIcon = Icons.keyboard_arrow_down_rounded,
  }) {
    return Material(
      color: AppColors.classicInner(isDark).withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasValue
                  ? AppColors.gold.withValues(alpha: 0.65)
                  : AppColors.classicBorder(isDark),
              width: hasValue ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: hasValue
                    ? AppColors.classicGold(isDark)
                    : AppColors.classicHint(isDark),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: hasValue ? FontWeight.w800 : FontWeight.w600,
                    color: hasValue
                        ? AppColors.classicText(isDark)
                        : AppColors.classicHint(isDark),
                  ),
                ),
              ),
              if (onTap != null)
                Icon(
                  trailingIcon,
                  size: 20,
                  color: AppColors.classicHint(isDark),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ===================================
  // اختيار العميل
  // ===================================
  Widget _buildClientSelector(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('العميل *', isDark),
        const SizedBox(height: 8),
        _pickerField(
          isDark,
          icon: Icons.person_outline_rounded,
          text: _selectedPartyName ?? 'اختر العميل...',
          hasValue: _selectedPartyId != null,
          onTap: _isEditing
              ? null
              : () {
                  AppHaptics.tap();
                  _showClientSearchSheet();
                },
          trailingIcon: Icons.search_rounded,
        ),
      ],
    );
  }

  // ===================================
  // البحث عن عميل - Bottom Sheet
  // ===================================
  void _showClientSearchSheet() {
    final isDark = ThemeService().isDarkMode;
    List<Map<String, dynamic>> searchResults = [];
    bool isSearching = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Directionality(
          textDirection: ui.TextDirection.rtl,
          child: Container(
            height: MediaQuery.of(sheetContext).size.height * 0.8,
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.classicHint(isDark)
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        'بحث عن عميل',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextField(
                      controller: _clientSearchController,
                      autofocus: true,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.classicText(isDark),
                      ),
                      decoration: InputDecoration(
                        hintText: 'ابحث بالاسم أو رقم الهاتف...',
                        hintStyle: TextStyle(
                          fontSize: 13.5,
                          color: AppColors.classicHint(isDark),
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: AppColors.classicGold(isDark),
                        ),
                        suffixIcon: isSearching
                            ? Padding(
                                padding: const EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.classicGold(isDark),
                                  ),
                                ),
                              )
                            : null,
                        filled: true,
                        fillColor: AppColors.classicInner(isDark)
                            .withValues(alpha: 0.55),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(
                            color: AppColors.classicBorder(isDark),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(
                            color: AppColors.classicBorder(isDark),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: const BorderSide(color: AppColors.gold),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      onChanged: (value) async {
                        if (value.length < 2) {
                          setSheetState(() => searchResults = []);
                          return;
                        }

                        setSheetState(() => isSearching = true);

                        final results = await ComplaintsService.searchClients(
                          value,
                        );
                        if (!sheetContext.mounted) return;
                        setSheetState(() {
                          searchResults = results;
                          isSearching = false;
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: searchResults.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.person_search_rounded,
                                  size: 56,
                                  color: AppColors.classicHint(isDark),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'ابحث عن العميل',
                                  style: TextStyle(
                                    color: AppColors.classicHint(isDark),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            itemCount: searchResults.length,
                            itemBuilder: (context, index) {
                              final client = searchResults[index];
                              final phone = '${client['Phone'] ?? ''}'.trim();
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Material(
                                  color: AppColors.classicInner(isDark)
                                      .withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(16),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () {
                                      AppHaptics.selection();
                                      setState(() {
                                        _selectedPartyId = client['PartyID'];
                                        _selectedPartyName =
                                            client['PartyName'];
                                      });
                                      _clientSearchController.clear();
                                      Navigator.pop(sheetContext);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: AppColors.classicBorder(
                                            isDark,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            backgroundColor: AppColors.gold
                                                .withValues(alpha: 0.2),
                                            child: Icon(
                                              Icons.person_rounded,
                                              color: AppColors.classicGold(
                                                isDark,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${client['PartyName'] ?? ''}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 14,
                                                    color:
                                                        AppColors.classicText(
                                                          isDark,
                                                        ),
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                if (phone.isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Directionality(
                                                    textDirection:
                                                        ui.TextDirection.ltr,
                                                    child: Align(
                                                      alignment:
                                                          Alignment.centerRight,
                                                      child: Text(
                                                        phone,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 12.5,
                                                          color:
                                                              AppColors.classicText2(
                                                                isDark,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          Icon(
                                            Icons.arrow_forward_ios_rounded,
                                            size: 15,
                                            color: AppColors.classicHint(
                                              isDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ===================================
  // نوع الشكوى — قائمة ببحث في ورقة منسقة
  // ===================================
  String? get _selectedTypeName {
    for (final type in _complaintTypes) {
      if (type.typeId == _selectedTypeId) {
        return type.typeNameAr ?? type.typeName;
      }
    }
    return null;
  }

  Widget _buildTypeSelector(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('نوع الشكوى *', isDark),
        const SizedBox(height: 8),
        _pickerField(
          isDark,
          icon: Icons.category_outlined,
          text: _selectedTypeName ?? 'اختر نوع الشكوى',
          hasValue: _selectedTypeId != null,
          onTap: () {
            AppHaptics.tap();
            _showTypeSearchSheet(isDark);
          },
        ),
      ],
    );
  }

  void _showTypeSearchSheet(bool isDark) {
    String query = '';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final visible = _complaintTypes.where((t) {
            if (query.trim().isEmpty) return true;
            final name = (t.typeNameAr ?? t.typeName ?? '').toLowerCase();
            return name.contains(query.trim().toLowerCase());
          }).toList();

          return Directionality(
            textDirection: ui.TextDirection.rtl,
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetContext).size.height * 0.8,
              ),
              decoration: BoxDecoration(
                color: AppColors.classicCard(isDark),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    10,
                    18,
                    18 + MediaQuery.of(sheetContext).viewInsets.bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: AppColors.classicHint(isDark)
                                .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'نوع الشكوى',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        autofocus: true,
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.classicText(isDark),
                        ),
                        decoration: InputDecoration(
                          hintText: 'ابحث في الأنواع...',
                          hintStyle: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.classicHint(isDark),
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: AppColors.classicGold(isDark),
                          ),
                          filled: true,
                          fillColor: AppColors.classicInner(isDark)
                              .withValues(alpha: 0.55),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(999),
                            borderSide: BorderSide(
                              color: AppColors.classicBorder(isDark),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(999),
                            borderSide: BorderSide(
                              color: AppColors.classicBorder(isDark),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(999),
                            borderSide: const BorderSide(color: AppColors.gold),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                        onChanged: (value) =>
                            setSheetState(() => query = value),
                      ),
                      const SizedBox(height: 12),
                      Flexible(
                        child: visible.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 24,
                                ),
                                child: Center(
                                  child: Text(
                                    'لا توجد أنواع مطابقة للبحث',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppColors.classicText2(isDark),
                                    ),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                shrinkWrap: true,
                                itemCount: visible.length,
                                itemBuilder: (context, index) {
                                  final type = visible[index];
                                  final selected =
                                      type.typeId == _selectedTypeId;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Material(
                                      color: selected
                                          ? AppColors.gold.withValues(
                                              alpha: isDark ? 0.2 : 0.14,
                                            )
                                          : AppColors.classicInner(isDark)
                                                .withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(14),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: () {
                                          AppHaptics.selection();
                                          setState(
                                            () => _selectedTypeId = type.typeId,
                                          );
                                          Navigator.pop(sheetContext);
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 13,
                                          ),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            border: Border.all(
                                              color: selected
                                                  ? AppColors.gold
                                                  : AppColors.classicBorder(
                                                      isDark,
                                                    ),
                                              width: selected ? 1.5 : 1,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  type.typeNameAr ??
                                                      type.typeName ??
                                                      '',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: selected
                                                        ? FontWeight.w900
                                                        : FontWeight.w700,
                                                    color:
                                                        AppColors.classicText(
                                                          isDark,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                              if (selected)
                                                Icon(
                                                  Icons.check_circle_rounded,
                                                  size: 20,
                                                  color: AppColors.classicGold(
                                                    isDark,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ===================================
  // عنوان الشكوى
  // ===================================
  Widget _buildSubjectField(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('عنوان الشكوى *', isDark),
        const SizedBox(height: 8),
        TextFormField(
          controller: _subjectController,
          style: TextStyle(fontSize: 14, color: AppColors.classicText(isDark)),
          decoration: _fieldDecoration(
            isDark,
            hint: 'أدخل عنوان الشكوى',
            prefixIcon: Icons.title_rounded,
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'عنوان الشكوى مطلوب';
            }
            return null;
          },
        ),
      ],
    );
  }

  // ===================================
  // التفاصيل
  // ===================================
  Widget _buildDetailsField(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('تفاصيل الشكوى *', isDark),
        const SizedBox(height: 8),
        TextFormField(
          controller: _detailsController,
          maxLines: 5,
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: AppColors.classicText(isDark),
          ),
          decoration: _fieldDecoration(
            isDark,
            hint: 'اكتب تفاصيل الشكوى هنا...',
          ).copyWith(alignLabelWithHint: true),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'تفاصيل الشكوى مطلوبة';
            }
            return null;
          },
        ),
      ],
    );
  }

  // ===================================
  // الأولوية — شيبس مريحة بنفس القيم
  // ===================================
  Widget _buildPrioritySelector(bool isDark) {
    final priorities = <(int, String, Color)>[
      (1, 'عالية جداً', AppColors.classicError(isDark)),
      (2, 'عالية', AppColors.classicWarning(isDark)),
      (3, 'متوسطة', AppStatus.overdue),
      (4, 'منخفضة', AppColors.classicSuccess(isDark)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('الأولوية', isDark),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (id, name, color) in priorities)
              _choiceChip(
                isDark,
                label: name,
                color: color,
                isSelected: _selectedPriority == id,
                onTap: () {
                  AppHaptics.selection();
                  setState(() => _selectedPriority = id);
                },
              ),
          ],
        ),
      ],
    );
  }

  // ===================================
  // التاريخ
  // ===================================
  Widget _buildDateSelector(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('التاريخ', isDark),
        const SizedBox(height: 8),
        _pickerField(
          isDark,
          icon: Icons.calendar_today_outlined,
          text: _formatArabicDate(_complaintDate),
          hasValue: true,
          onTap: () async {
            AppHaptics.tap();
            final picked = await showDatePicker(
              context: context,
              initialDate: _complaintDate,
              firstDate: DateTime(2020),
              lastDate: DateTime.now(),
              builder: (context, child) {
                // تباين صريح فاتح/داكن بدل ثيم داكن ثابت
                return Theme(
                  data: Theme.of(context).copyWith(
                    colorScheme: isDark
                        ? ColorScheme.dark(
                            primary: AppColors.gold,
                            onPrimary: AppColors.navy,
                            surface: AppColors.classicCard(true),
                            onSurface: AppColors.classicText(true),
                          )
                        : ColorScheme.light(
                            primary: AppColors.classicGoldDeep,
                            onPrimary: Colors.white,
                            surface: AppColors.classicCard(false),
                            onSurface: AppColors.classicText(false),
                          ),
                  ),
                  child: child!,
                );
              },
            );
            if (picked != null && mounted) {
              setState(() => _complaintDate = picked);
            }
          },
        ),
      ],
    );
  }

  // ===================================
  // الحالة (للتعديل فقط) — شيبس بنفس القيم
  // ===================================
  Widget _buildStatusSelector(bool isDark) {
    final statuses = <(int, String, Color)>[
      (1, 'جديدة', AppColors.classicInfo(isDark)),
      (2, 'قيد الحل', AppColors.classicWarning(isDark)),
      (3, 'انتظار', AppColors.classicWarning(isDark)),
      (4, 'محلولة', AppColors.classicSuccess(isDark)),
      (5, 'مرفوضة', AppColors.classicError(isDark)),
      (6, 'مصعدة', AppStatus.editPending),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('الحالة', isDark),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (id, name, color) in statuses)
              _choiceChip(
                isDark,
                label: name,
                color: color,
                isSelected: _selectedStatus == id,
                onTap: () {
                  AppHaptics.selection();
                  setState(() => _selectedStatus = id);
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _choiceChip(
    bool isDark, {
    required String label,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: isSelected
          ? color.withValues(alpha: isDark ? 0.24 : 0.14)
          : AppColors.classicInner(isDark).withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected ? color : AppColors.classicBorder(isDark),
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                    color: isSelected ? color : AppColors.classicText2(isDark),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatArabicDate(DateTime date) {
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
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  // ===================================
  // Label Helper
  // ===================================
  Widget _buildLabel(String text, bool isDark) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w900,
        color: AppColors.classicText(isDark),
      ),
    );
  }

  // ===================================
  // Messages
  // ===================================
  void _showError(String message) {
    AppSnackbar.show(context, message, type: AppSnackType.error);
  }

  void _showSuccess(String message) {
    AppSnackbar.show(context, message, type: AppSnackType.success);
  }
}
