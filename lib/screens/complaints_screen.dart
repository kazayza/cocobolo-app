import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/arabic_search.dart';
import '../models/complaint_model.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/complaints_service.dart';
import '../services/design_tokens.dart';
import '../services/misc_service.dart';
import '../services/permission_service.dart';
import '../services/theme_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/design_kit.dart';
import 'add_complaint_screen.dart';
import 'complaint_details_screen.dart';
import 'misc/misc_common.dart';

/// الشكاوى — هوية «الكلاسي الهادئ»: هيدر كحلي مدمج متدرج بخط ذهبي،
/// بلاطات حالة متساوية بعدّادات حقيقية هي الفلتر نفسه، بحث حبة بيضاء
/// وفلاتر في ورقة منسقة، وكروت بيضاء بكل البيانات في شبكة موسومة.
class ComplaintsScreen extends StatefulWidget {
  final int userId;
  final String username;

  const ComplaintsScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen> {
  bool _isLoading = true;
  List<ComplaintModel> _complaints = [];
  List<ComplaintModel> _filteredComplaints = [];
  String? _error;

  // الفلاتر
  int? _selectedStatus;
  int? _selectedPriority;
  int? _selectedTypeId;
  String _searchQuery = '';
  DateTime? _dateFrom;
  DateTime? _dateTo;
  bool _openOnly = false;
  List<ComplaintTypeModel> _types = [];

  // تسمية الفترة المختارة حاليًا (لإبراز الشيب الصحيح فقط)
  String _selectedPeriod = 'الكل';

  final TextEditingController _searchController = TextEditingController();
  final MiscService _miscService = MiscService.instance;
  final PermissionService _permissions = PermissionService();
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _loadComplaints();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ===================================
  // تحميل الشكاوى
  // ===================================
  Future<void> _loadComplaints() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final complaints = await ComplaintsService.getAllComplaints(
        status: _selectedStatus,
        priority: _selectedPriority,
        typeId: _selectedTypeId,
        search: _searchQuery.trim().isEmpty ? null : _searchQuery.trim(),
        dateFrom: _dateFrom != null
            ? _dateFrom!.toIso8601String().substring(0, 10)
            : null,
        dateTo: _dateTo != null
            ? _dateTo!.toIso8601String().substring(0, 10)
            : null,
        openOnly: _openOnly,
      );
      final types = await ComplaintsService.getComplaintTypes();
      if (!mounted) return;
      setState(() {
        _types = types;
        _complaints = complaints;
        _applyFilters();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'فشل في تحميل الشكاوى';
        _isLoading = false;
      });
    }
  }

  // ===================================
  // تطبيق الفلاتر
  // ===================================
  void _applyFilters() {
    List<ComplaintModel> filtered = List.from(_complaints);

    // فلتر الحالة
    if (_selectedStatus != null) {
      filtered = filtered.where((c) => c.status == _selectedStatus).toList();
    }

    // فلتر الأولوية
    if (_selectedPriority != null) {
      filtered = filtered
          .where((c) => c.priority == _selectedPriority)
          .toList();
    }

    // فلتر النوع
    if (_selectedTypeId != null) {
      filtered = filtered.where((c) => c.typeId == _selectedTypeId).toList();
    }

    // المفتوحة فقط
    if (_openOnly) {
      filtered = filtered.where((c) => c.status != 4 && c.status != 5).toList();
    }

    // فلتر التاريخ
    if (_dateFrom != null) {
      filtered = filtered.where((c) {
        if (c.complaintDate == null) return false;
        return !c.complaintDate!.isBefore(_dateFrom!);
      }).toList();
    }
    if (_dateTo != null) {
      filtered = filtered.where((c) {
        if (c.complaintDate == null) return false;
        return !c.complaintDate!.isAfter(_dateTo!);
      }).toList();
    }

    // فلتر البحث بالتطبيع العربي الموحد.
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where(
            (c) =>
                containsArabic(c.subject, _searchQuery) ||
                containsArabic(c.clientName ?? '', _searchQuery) ||
                containsArabic(c.complaintType ?? '', _searchQuery),
          )
          .toList();
    }

    setState(() {
      _filteredComplaints = filtered;
    });
  }

  // ===================================
  // حساب الإحصائيات
  // ===================================
  Map<String, int> get _stats {
    return {
      'total': _complaints.length,
      'new': _complaints.where((c) => c.status == 1).length,
      'inProgress': _complaints.where((c) => c.status == 2).length,
      'waiting': _complaints.where((c) => c.status == 3).length,
      'resolved': _complaints.where((c) => c.status == 4).length,
      'rejected': _complaints.where((c) => c.status == 5).length,
      'escalated': _complaints.where((c) => c.status == 6).length,
    };
  }

  bool get _hasActiveFilters =>
      _selectedStatus != null ||
      _selectedPriority != null ||
      _selectedTypeId != null ||
      _searchQuery.isNotEmpty ||
      _dateFrom != null ||
      _dateTo != null ||
      _openOnly;

  int get _activeSheetFilters =>
      (_selectedPriority != null ? 1 : 0) +
      (_selectedTypeId != null ? 1 : 0) +
      (_openOnly ? 1 : 0) +
      ((_dateFrom != null || _dateTo != null) ? 1 : 0);

  void _clearFilters() {
    AppHaptics.tap();
    _searchController.clear();
    setState(() {
      _selectedStatus = null;
      _selectedPriority = null;
      _selectedTypeId = null;
      _searchQuery = '';
      _dateFrom = null;
      _dateTo = null;
      _openOnly = false;
      _selectedPeriod = 'الكل';
    });
    _loadComplaints();
  }


  Future<void> _exportComplaints() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _miscService.getCsvBytes(
        '/api/complaints/export',
        query: <String, dynamic>{
          'status': _selectedStatus,
          'priority': _selectedPriority,
          'typeId': _selectedTypeId,
          'search':
              _searchQuery.trim().isEmpty ? null : _searchQuery.trim(),
          'dateFrom': _dateFrom?.toIso8601String().substring(0, 10),
          'dateTo': _dateTo?.toIso8601String().substring(0, 10),
          'openOnly': _openOnly ? 'true' : null,
        },
      );
      if (!mounted) return;
      await xShareCsv(
        context,
        bytes: bytes,
        fileName: 'complaints-export.csv',
        text: 'تصدير الشكاوى',
      );
    } catch (e) {
      if (mounted) xSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _manageComplaintTypes() async {
    var types = <Map<String, dynamic>>[];
    var loading = true;
    var busy = false;
    String? loadError;
    // يُضبط عند إغلاق الورقة حتى لا يُستدعى setSheet بعد التخلص منها،
    // ويضمن أن التحميل الأول يبدأ مرة واحدة خارج البناء.
    var sheetOpen = true;
    var loadStarted = false;

    Future<void> loadTypes(StateSetter setSheet) async {
      try {
        types = await _miscService.complaintTypesAll();
        loadError = null;
      } catch (e) {
        loadError = e.toString();
      }
      loading = false;
      if (sheetOpen) setSheet(() {});
    }

    Future<void> editType(
      StateSetter setSheet, {
      Map<String, dynamic>? existing,
    }) async {
      final typeName =
          TextEditingController(text: xStr(existing?['TypeName']));
      final typeNameAr =
          TextEditingController(text: xStr(existing?['TypeNameAr']));
      var isActive = existing == null || xBool(existing['IsActive']);
      var saving = false;
      await xSheet<void>(
        context,
        title: existing == null ? 'نوع شكوى جديد' : 'تعديل نوع الشكوى',
        body: (setEditSheet) {
          final isDark = ThemeService().isDarkMode;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              XTextField(
                label: 'اسم النوع',
                controller: typeName,
                requiredMark: true,
              ),
              const SizedBox(height: 12),
              XTextField(
                label: 'الاسم بالعربية',
                controller: typeNameAr,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                value: isActive,
                onChanged: (value) =>
                    setEditSheet(() => isActive = value),
                contentPadding: EdgeInsets.zero,
                activeThumbColor: AppColors.gold,
                title: Text(
                  'النوع نشط',
                  style: xStyle(
                    size: 13.5,
                    weight: FontWeight.w700,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              GoldButton(
                label: existing == null ? 'إضافة النوع' : 'حفظ النوع',
                icon: Icons.save_rounded,
                onPressed: saving
                    ? null
                    : () async {
                        if (typeName.text.trim().isEmpty) {
                          xSnack(context, 'اسم النوع مطلوب',
                              error: true);
                          return;
                        }
                        setEditSheet(() => saving = true);
                        try {
                          final body = <String, dynamic>{
                            'typeName': typeName.text.trim(),
                            'typeNameAr': typeNameAr.text.trim(),
                            'isActive': isActive,
                          };
                          final result = existing == null
                              ? await _miscService
                                  .createComplaintType(body)
                              : await _miscService.updateComplaintType(
                                  xInt(existing['TypeID']),
                                  body,
                                );
                          if (!context.mounted) return;
                          Navigator.pop(context);
                          xSnack(
                            context,
                            xStr(result['message'], 'تم الحفظ'),
                          );
                          loading = true;
                          if (sheetOpen) setSheet(() {});
                          await loadTypes(setSheet);
                          await _loadComplaints();
                        } catch (e) {
                          if (context.mounted) {
                            xSnack(context, e.toString(),
                                error: true);
                          }
                          setEditSheet(() => saving = false);
                        }
                      },
              ),
            ],
          );
        },
      );
      // الورقة أُغلقت: تحرير كنترولرات الحقول بعد اكتمال الإغلاق.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        typeName.dispose();
        typeNameAr.dispose();
      });
    }

    await xSheet<void>(
      context,
      title: 'إدارة أنواع الشكاوى',
      body: (setSheet) {
        if (!loadStarted) {
          loadStarted = true;
          // بدء التحميل بعد أول إطار، لا أثناء البناء، ومرة واحدة.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (sheetOpen) loadTypes(setSheet);
          });
        }
        final isDark = ThemeService().isDarkMode;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: AppLoading(message: 'جارٍ تحميل الأنواع…'),
              )
            else if (loadError != null)
              AppError(
                message: loadError!,
                onRetry: () {
                  loading = true;
                  setSheet(() {});
                  loadTypes(setSheet);
                },
              )
            else if (types.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: AppEmpty(
                  message: 'لا توجد أنواع شكاوى',
                  hint: 'أضف أول نوع من الزر بالأسفل',
                  icon: Icons.category_rounded,
                ),
              )
            else
              for (final type in types) ...[
                xCard(
                  context,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              xStr(
                                type['TypeNameAr'],
                                xStr(type['TypeName'], 'نوع شكوى'),
                              ),
                              style: xStyle(
                                size: 14.5,
                                weight: FontWeight.w800,
                                color: AppColors.classicText(isDark),
                              ),
                            ),
                          ),
                          StatusBadge(
                            label:
                                xBool(type['IsActive']) ? 'نشط' : 'معطل',
                            color: xBool(type['IsActive'])
                                ? AppColors.classicSuccess(isDark)
                                : AppColors.classicError(isDark),
                            small: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      xInfoLine(
                        context,
                        icon: Icons.label_rounded,
                        label: 'اسم النوع',
                        value: xStr(type['TypeName'], '—'),
                      ),
                      xInfoLine(
                        context,
                        icon: Icons.report_problem_rounded,
                        label: 'شكاوى مرتبطة',
                        value: '${xInt(type['ComplaintsCount'])} شكوى',
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: XActionButton(
                              label: 'تعديل',
                              icon: Icons.edit_rounded,
                              color: AppColors.classicGold(isDark),
                              busy: busy,
                              onTap: () =>
                                  editType(setSheet, existing: type),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: XActionButton(
                              label: 'حذف',
                              icon: Icons.delete_outline_rounded,
                              color: AppColors.classicError(isDark),
                              busy: busy,
                              onTap: () async {
                                final confirmed = await xConfirm(
                                  context,
                                  title: 'حذف نوع الشكوى',
                                  message:
                                      'سيُحذف «${xStr(type['TypeNameAr'], xStr(type['TypeName']))}». '
                                      'إن ارتبط بشكاوى سيرفض الخادم الحذف.',
                                  confirmLabel: 'حذف النوع',
                                  danger: true,
                                );
                                if (!confirmed || !context.mounted) {
                                  return;
                                }
                                busy = true;
                                setSheet(() {});
                                try {
                                  final result = await _miscService
                                      .deleteComplaintType(
                                    xInt(type['TypeID']),
                                  );
                                  if (!context.mounted) return;
                                  xSnack(
                                    context,
                                    xStr(result['message'], 'تم الحذف'),
                                  );
                                  loading = true;
                                  setSheet(() {});
                                  await loadTypes(setSheet);
                                  await _loadComplaints();
                                } catch (e) {
                                  if (context.mounted) {
                                    xSnack(context, e.toString(),
                                        error: true);
                                  }
                                } finally {
                                  busy = false;
                                  if (context.mounted && sheetOpen) {
                                    setSheet(() {});
                                  }
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 6),
            GoldButton(
              label: 'نوع شكوى جديد',
              icon: Icons.add_rounded,
              onPressed: busy ? null : () => editType(setSheet),
            ),
          ],
        );
      },
    );
    sheetOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService().isDarkMode;

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_Complaints_Main'),
        backgroundColor: AppColors.classicBg(isDark),
        body: Column(
          children: [
            _buildHeader(isDark),
            Expanded(
              child: _isLoading
                  ? const AppLoading(message: 'جاري تحميل الشكاوى...')
                  : _error != null
                  ? AppError(message: _error!, onRetry: _loadComplaints)
                  : _filteredComplaints.isEmpty
                  ? _buildEmptyState(isDark)
                  : _buildComplaintsList(isDark),
            ),
          ],
        ),
        floatingActionButton: _buildFAB(isDark),
      ),
    );
  }

  // ===================================
  // الهيدر الكحلي المدمج: عنوان + بلاطات حالة + بحث وفلاتر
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
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      const AppDrawerMenuButton(color: Colors.white),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'الشكاوى',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              _isLoading
                                  ? 'جاري التحميل...'
                                  : '${_filteredComplaints.length} شكوى معروضة',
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
                      if (_permissions.canManageComplaintTypes ||
                          _permissions.canExportComplaints)
                        PopupMenuButton<String>(
                          tooltip: 'إجراءات إدارية',
                          icon: const Icon(
                            Icons.more_vert_rounded,
                            color: AppColors.goldLight,
                          ),
                          color: AppColors.classicCard(isDark),
                          onSelected: (value) {
                            AppHaptics.tap();
                            if (value == 'types') {
                              _manageComplaintTypes();
                            } else if (value == 'export') {
                              _exportComplaints();
                            }
                          },
                          itemBuilder: (menuContext) => [
                            if (_permissions.canManageComplaintTypes)
                              PopupMenuItem<String>(
                                value: 'types',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.category_rounded,
                                      size: 19,
                                      color: AppColors.classicGold(isDark),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'إدارة أنواع الشكاوى',
                                      style: TextStyle(
                                        color:
                                            AppColors.classicText(isDark),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (_permissions.canExportComplaints)
                              PopupMenuItem<String>(
                                value: 'export',
                                enabled: !_exporting,
                                child: Row(
                                  children: [
                                    if (_exporting)
                                      SizedBox(
                                        width: 19,
                                        height: 19,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color:
                                              AppColors.classicGold(isDark),
                                        ),
                                      )
                                    else
                                      Icon(
                                        Icons.file_download_rounded,
                                        size: 19,
                                        color:
                                            AppColors.classicGold(isDark),
                                      ),
                                    const SizedBox(width: 10),
                                    Text(
                                      _exporting
                                          ? 'جارٍ تصدير الشكاوى…'
                                          : 'تصدير الشكاوى CSV',
                                      style: TextStyle(
                                        color:
                                            AppColors.classicText(isDark),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      IconButton(
                        tooltip: 'تحديث',
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: AppColors.goldLight,
                        ),
                        onPressed: () {
                          AppHaptics.tap();
                          _loadComplaints();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildStatusTiles(),
                  const SizedBox(height: 12),
                  _buildSearchRow(isDark),
                ],
              ),
            ),
            // خط ذهبي محدود أسفل الهيدر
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

  // بلاطات حالة متساوية بعدّادات حقيقية — هي الفلتر نفسه
  Widget _buildStatusTiles() {
    final tiles = <(int?, String, int, Color)>[
      (null, 'الكل', _stats['total']!, AppColors.goldLight),
      (1, 'جديدة', _stats['new']!, AppColors.classicInfo(true)),
      (2, 'قيد الحل', _stats['inProgress']!, AppColors.classicWarning(true)),
      (3, 'انتظار', _stats['waiting']!, AppColors.classicWarning(true)),
      (4, 'محلولة', _stats['resolved']!, AppColors.classicSuccess(true)),
      (5, 'مرفوضة', _stats['rejected']!, AppColors.classicError(true)),
      (6, 'مصعدة', _stats['escalated']!, const Color(0xFFCE93D8)),
    ];
    Widget rowOf(List<(int?, String, int, Color)> part, {bool padEnd = false}) {
      return Row(
        children: [
          for (var i = 0; i < part.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _buildStatusTile(part[i])),
          ],
          if (padEnd) ...[
            const SizedBox(width: 8),
            const Expanded(child: SizedBox.shrink()),
          ],
        ],
      );
    }

    return Column(
      children: [
        rowOf(tiles.sublist(0, 4)),
        const SizedBox(height: 8),
        rowOf(tiles.sublist(4), padEnd: true),
      ],
    );
  }

  Widget _buildStatusTile((int?, String, int, Color) tile) {
    final (status, title, count, color) = tile;
    final isSelected = _selectedStatus == status;
    return Material(
      color: isSelected
          ? AppColors.gold.withValues(alpha: 0.22)
          : Colors.white.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          AppHaptics.selection();
          setState(() {
            _selectedStatus = (status != null && _selectedStatus == status)
                ? null
                : status;
            _applyFilters();
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? AppColors.gold
                  : Colors.white.withValues(alpha: 0.14),
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  count.toString(),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: isSelected ? AppColors.goldLight : color,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: Colors.white.withValues(
                      alpha: isSelected ? 1 : 0.72,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // بحث حبة بيضاء + زر فلاتر
  Widget _buildSearchRow(bool isDark) {
    return Row(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: TextField(
              controller: _searchController,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.classicText(isDark),
              ),
              decoration: InputDecoration(
                hintText: 'بحث بالعنوان أو اسم العميل...',
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: AppColors.classicHint(isDark),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AppColors.classicGold(isDark),
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(
                          Icons.clear_rounded,
                          color: AppColors.classicHint(isDark),
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _applyFilters();
                          });
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                  _applyFilters();
                });
              },
            ),
          ),
        ),
        const SizedBox(width: 10),
        Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: _activeSheetFilters > 0
                  ? AppColors.gold
                  : Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () {
                  AppHaptics.tap();
                  _showFiltersSheet(isDark);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _activeSheetFilters > 0
                          ? AppColors.gold
                          : Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 18,
                        color: _activeSheetFilters > 0
                            ? AppColors.navy
                            : AppColors.goldLight,
                      ),
                      const SizedBox(width: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'فلاتر',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _activeSheetFilters > 0
                                ? AppColors.navy
                                : Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_activeSheetFilters > 0)
              PositionedDirectional(
                top: -6,
                end: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.classicError(isDark),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$_activeSheetFilters',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // ===================================
  // ورقة الفلاتر: أولوية / نوع (ببحث) / مفتوحة فقط / فترة
  // ===================================
  void _showFiltersSheet(bool isDark) {
    String typeQuery = '';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          void refresh(VoidCallback fn) {
            setState(fn);
            setSheetState(() {});
          }

          final visibleTypes = _types.where((t) {
            if (typeQuery.trim().isEmpty) return true;
            return containsArabic(
              t.typeNameAr ?? t.typeName ?? '',
              typeQuery.trim(),
            );
          }).toList();

          return Directionality(
            textDirection: ui.TextDirection.rtl,
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetContext).size.height * 0.85,
              ),
              decoration: BoxDecoration(
                color: AppColors.classicCard(isDark),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    10,
                    18,
                    18 + MediaQuery.of(sheetContext).viewInsets.bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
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
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'فلاتر الشكاوى',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: AppColors.classicText(isDark),
                              ),
                            ),
                          ),
                          if (_hasActiveFilters)
                            TextButton.icon(
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                _clearFilters();
                              },
                              icon: const Icon(
                                Icons.filter_alt_off_rounded,
                                size: 18,
                              ),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('مسح الكل', maxLines: 1),
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.classicGold(isDark),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _sheetLabel(isDark, 'الأولوية'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _filterChip(
                            isDark,
                            'الكل',
                            _selectedPriority == null,
                            () {
                              AppHaptics.selection();
                              refresh(() {
                                _selectedPriority = null;
                                _applyFilters();
                              });
                            },
                          ),
                          _filterChip(
                            isDark,
                            'عالية جداً',
                            _selectedPriority == 1,
                            () => _pickPriority(refresh, 1),
                            color: AppColors.classicError(isDark),
                          ),
                          _filterChip(
                            isDark,
                            'عالية',
                            _selectedPriority == 2,
                            () => _pickPriority(refresh, 2),
                            color: AppColors.classicWarning(isDark),
                          ),
                          _filterChip(
                            isDark,
                            'متوسطة',
                            _selectedPriority == 3,
                            () => _pickPriority(refresh, 3),
                            color: AppColors.classicWarning(isDark),
                          ),
                          _filterChip(
                            isDark,
                            'منخفضة',
                            _selectedPriority == 4,
                            () => _pickPriority(refresh, 4),
                            color: AppColors.classicSuccess(isDark),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _sheetLabel(isDark, 'نوع الشكوى'),
                      const SizedBox(height: 8),
                      TextField(
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.classicText(isDark),
                        ),
                        decoration: InputDecoration(
                          hintText: 'ابحث في الأنواع...',
                          hintStyle: TextStyle(
                            fontSize: 13,
                            color: AppColors.classicHint(isDark),
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: AppColors.classicGold(isDark),
                          ),
                          filled: true,
                          fillColor: AppColors.classicInner(isDark),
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
                            vertical: 11,
                          ),
                        ),
                        onChanged: (value) =>
                            setSheetState(() => typeQuery = value),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _filterChip(
                            isDark,
                            'كل الأنواع',
                            _selectedTypeId == null,
                            () {
                              AppHaptics.selection();
                              refresh(() => _selectedTypeId = null);
                              _loadComplaints();
                            },
                          ),
                          for (final t in visibleTypes)
                            _filterChip(
                              isDark,
                              t.typeNameAr ?? t.typeName ?? '?',
                              _selectedTypeId == t.typeId,
                              () {
                                AppHaptics.selection();
                                refresh(() => _selectedTypeId = t.typeId);
                                _loadComplaints();
                              },
                            ),
                          if (visibleTypes.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                'لا توجد أنواع مطابقة للبحث',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.classicText2(isDark),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _sheetLabel(isDark, 'حالة الفتح'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _filterChip(
                            isDark,
                            'مفتوحة فقط',
                            _openOnly,
                            () {
                              AppHaptics.selection();
                              refresh(() => _openOnly = !_openOnly);
                              _loadComplaints();
                            },
                            icon: Icons.lock_open_rounded,
                            color: AppColors.classicSuccess(isDark),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _sheetLabel(isDark, 'الفترة'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _filterChip(
                            isDark,
                            'الكل',
                            _selectedPeriod == 'الكل',
                            () {
                              AppHaptics.selection();
                              refresh(() {
                                _selectedPeriod = 'الكل';
                                _dateFrom = null;
                                _dateTo = null;
                              });
                              _loadComplaints();
                            },
                          ),
                          _filterChip(
                            isDark,
                            'اليوم',
                            _selectedPeriod == 'اليوم',
                            () {
                              AppHaptics.selection();
                              final now = DateTime.now();
                              refresh(() {
                                _selectedPeriod = 'اليوم';
                                _dateFrom = DateTime(
                                  now.year,
                                  now.month,
                                  now.day,
                                );
                                _dateTo = now;
                              });
                              _loadComplaints();
                            },
                          ),
                          _filterChip(
                            isDark,
                            'آخر أسبوع',
                            _selectedPeriod == 'آخر أسبوع',
                            () {
                              AppHaptics.selection();
                              final now = DateTime.now();
                              refresh(() {
                                _selectedPeriod = 'آخر أسبوع';
                                _dateFrom = now.subtract(
                                  const Duration(days: 7),
                                );
                                _dateTo = now;
                              });
                              _loadComplaints();
                            },
                          ),
                          _filterChip(
                            isDark,
                            'آخر شهر',
                            _selectedPeriod == 'آخر شهر',
                            () {
                              AppHaptics.selection();
                              final now = DateTime.now();
                              refresh(() {
                                _selectedPeriod = 'آخر شهر';
                                _dateFrom = now.subtract(
                                  const Duration(days: 30),
                                );
                                _dateTo = now;
                              });
                              _loadComplaints();
                            },
                          ),
                          _filterChip(
                            isDark,
                            'مخصص',
                            _selectedPeriod == 'مخصص',
                            () async {
                              AppHaptics.selection();
                              Navigator.pop(sheetContext);
                              await _pickCustomRange();
                            },
                            icon: Icons.date_range_rounded,
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            AppHaptics.tap();
                            Navigator.pop(sheetContext);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.gold,
                            foregroundColor: AppColors.navy,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'عرض النتائج',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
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

  void _pickPriority(void Function(VoidCallback) refresh, int priority) {
    AppHaptics.selection();
    refresh(() {
      _selectedPriority = _selectedPriority == priority ? null : priority;
      _applyFilters();
    });
  }

  Widget _sheetLabel(bool isDark, String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w900,
        color: AppColors.classicText(isDark),
      ),
    );
  }

  Widget _filterChip(
    bool isDark,
    String label,
    bool isSelected,
    VoidCallback onTap, {
    Color? color,
    IconData? icon,
  }) {
    final chipColor = color ?? AppColors.classicGold(isDark);
    return Material(
      color: isSelected
          ? chipColor.withValues(alpha: isDark ? 0.24 : 0.14)
          : AppColors.classicInner(isDark).withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected ? chipColor : AppColors.classicBorder(isDark),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: isSelected
                      ? chipColor
                      : AppColors.classicText2(isDark),
                ),
                const SizedBox(width: 5),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                    color: isSelected
                        ? chipColor
                        : AppColors.classicText2(isDark),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final from = await showDatePicker(
      context: context,
      initialDate: _dateFrom ?? now.subtract(const Duration(days: 7)),
      firstDate: DateTime(2000),
      lastDate: now,
      helpText: 'من تاريخ',
      cancelText: 'إلغاء',
      confirmText: 'موافق',
    );
    if (from == null || !mounted) return;
    final to = await showDatePicker(
      context: context,
      initialDate: _dateTo ?? now,
      firstDate: from,
      lastDate: now,
      helpText: 'إلى تاريخ',
      cancelText: 'إلغاء',
      confirmText: 'موافق',
    );
    if (to == null || !mounted) return;
    setState(() {
      _selectedPeriod = 'مخصص';
      _dateFrom = from;
      _dateTo = to;
    });
    _loadComplaints();
  }

  // ===================================
  // قائمة الشكاوى
  // ===================================
  Widget _buildComplaintsList(bool isDark) {
    return RefreshIndicator(
      onRefresh: _loadComplaints,
      color: AppColors.classicGold(isDark),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 110),
        itemCount: _filteredComplaints.length,
        itemBuilder: (context, index) {
          return _Reveal(
            index: index,
            child: _buildComplaintCard(_filteredComplaints[index], isDark),
          );
        },
      ),
    );
  }

  // ===================================
  // كارت الشكوى — كل البيانات في شبكة موسومة عمودين، الفارغ مخفي
  // ===================================
  Widget _buildComplaintCard(ComplaintModel complaint, bool isDark) {
    final statusColor = _getStatusColor(complaint.status, isDark);
    final cells = _cardCells(complaint);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () async {
            AppHaptics.tap();
            final result = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ComplaintDetailsScreen(
                  complaintId: complaint.complaintId,
                  userId: widget.userId,
                  username: widget.username,
                ),
              ),
            );
            if (result == true) {
              _loadComplaints();
            }
          },
          child: Container(
            decoration: BoxDecoration(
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
            // شريط حالة بطول الكارت عبر Stack + PositionedDirectional
            child: Stack(
              children: [
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 5,
                    decoration: BoxDecoration(
                      color: statusColor,
                      borderRadius: const BorderRadiusDirectional.only(
                        topStart: Radius.circular(20),
                        bottomStart: Radius.circular(20),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              complaint.subject,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                height: 1.4,
                                color: AppColors.classicText(isDark),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _priorityBadge(complaint, isDark),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          _statusBadge(
                            complaint.statusText,
                            statusColor,
                            isDark,
                          ),
                          if (complaint.escalated && complaint.status != 6)
                            _statusBadge(
                              'مصعدة',
                              AppStatus.editPending,
                              isDark,
                              icon: Icons.arrow_upward_rounded,
                            ),
                        ],
                      ),
                      if (cells.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _infoGrid(cells, isDark),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<_InfoCell> _cardCells(ComplaintModel c) {
    String? clean(String? v) {
      final t = v?.trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    final cells = <_InfoCell>[];
    void add(
      IconData icon,
      String label,
      String? value, {
      bool ltr = false,
      bool wide = false,
    }) {
      final v = clean(value);
      if (v != null) {
        cells.add(_InfoCell(icon, label, v, ltr: ltr, wide: wide));
      }
    }

    add(Icons.person_outline_rounded, 'العميل', c.clientName ?? 'غير محدد');
    add(Icons.phone_outlined, 'الهاتف', c.phone, ltr: true);
    add(Icons.phone_outlined, 'هاتف إضافي', c.phone2, ltr: true);
    add(Icons.location_on_outlined, 'العنوان', c.address, wide: true);
    add(Icons.category_outlined, 'نوع الشكوى', c.complaintType);
    add(Icons.assignment_ind_outlined, 'المسؤول', c.assignedToName);
    add(Icons.phone_outlined, 'هاتف المسؤول', c.assignedToPhone, ltr: true);
    add(Icons.person_add_alt_outlined, 'المنشئ', c.createdBy);
    add(
      Icons.calendar_today_outlined,
      'تاريخ الشكوى',
      c.complaintDate == null ? null : _formatArabicDate(c.complaintDate),
    );
    add(
      Icons.schedule_rounded,
      'أيام الفتح',
      c.daysOpen > 0 ? '${c.daysOpen} يوم' : 'اليوم',
    );
    add(Icons.attach_file_rounded, 'المرفقات', '${c.attachmentsCount} مرفق');
    add(Icons.forum_outlined, 'المتابعات', '${c.followUpsCount} متابعة');
    add(Icons.inventory_2_outlined, 'المنتج المرتبط', c.productName);
    add(Icons.work_outline_rounded, 'الفرصة المرتبطة', c.opportunityProduct);
    add(Icons.description_outlined, 'التفاصيل', c.details, wide: true);
    add(Icons.check_circle_outline_rounded, 'الحل', c.solution, wide: true);
    add(
      Icons.event_available_outlined,
      'تاريخ الحل',
      c.solvedDate == null ? null : _formatArabicDate(c.solvedDate),
    );
    if (c.satisfactionLevel != null) {
      cells.add(
        _InfoCell(
          Icons.star_outline_rounded,
          'رضا العميل',
          '${c.satisfactionLevel}',
        ),
      );
    }
    add(Icons.arrow_upward_rounded, 'مصعدة إلى', c.escalatedToName);
    add(Icons.person_outline_rounded, 'صعّدها', c.escalatedByName);
    add(
      Icons.event_outlined,
      'تاريخ التصعيد',
      c.escalatedAt == null ? null : _formatArabicDate(c.escalatedAt),
    );
    add(Icons.report_outlined, 'سبب التصعيد', c.escalationReason, wide: true);
    return cells;
  }

  Widget _infoGrid(List<_InfoCell> cells, bool isDark) {
    final rows = <Widget>[];
    var i = 0;
    while (i < cells.length) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
      final cell = cells[i];
      if (cell.wide || i + 1 >= cells.length || cells[i + 1].wide) {
        rows.add(_infoCell(cell, isDark));
        i += 1;
      } else {
        rows.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _infoCell(cell, isDark)),
              const SizedBox(width: 8),
              Expanded(child: _infoCell(cells[i + 1], isDark)),
            ],
          ),
        );
        i += 2;
      }
    }
    return Column(children: rows);
  }

  Widget _infoCell(_InfoCell cell, bool isDark) {
    final value = Text(
      cell.value,
      maxLines: cell.wide ? 3 : 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        height: 1.45,
        color: AppColors.classicText(isDark),
      ),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark).withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(cell.icon, size: 14, color: AppColors.classicGold(isDark)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  cell.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.classicText2(isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          if (cell.ltr)
            Directionality(
              textDirection: ui.TextDirection.ltr,
              child: Align(alignment: Alignment.centerRight, child: value),
            )
          else
            value,
        ],
      ),
    );
  }

  Widget _priorityBadge(ComplaintModel complaint, bool isDark) {
    final color = _getPriorityColor(complaint.priority, isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.flag_rounded, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              complaint.priorityText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(
    String label,
    Color color,
    bool isDark, {
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===================================
  // حالة فارغة — بمسح الفلاتر إن وجدت
  // ===================================
  Widget _buildEmptyState(bool isDark) {
    if (_hasActiveFilters) {
      return AppEmpty(
        message: 'لا توجد شكاوى مطابقة',
        hint: 'جرّب تعديل البحث أو الفلاتر الحالية',
        icon: Icons.search_off_rounded,
        onRefresh: _clearFilters,
        refreshLabel: 'مسح الفلاتر',
      );
    }
    return const AppEmpty(
      message: 'لا توجد شكاوى',
      hint: 'اضغط على + لإضافة شكوى جديدة',
      icon: Icons.inbox_outlined,
    );
  }

  // ===================================
  // FAB
  // ===================================
  Widget _buildFAB(bool isDark) {
    return FloatingActionButton.extended(
      onPressed: () async {
        AppHaptics.tap();
        final result = await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddComplaintScreen(
              userId: widget.userId,
              username: widget.username,
            ),
          ),
        );
        if (result == true) {
          _loadComplaints();
        }
      },
      backgroundColor: AppColors.gold,
      foregroundColor: AppColors.navy,
      icon: const Icon(Icons.add_rounded, color: AppColors.navy),
      label: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'شكوى جديدة',
          maxLines: 1,
          style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w900),
        ),
      ),
    );
  }

  // ===================================
  // Helper Functions
  // ===================================
  Color _getStatusColor(int status, bool isDark) {
    switch (status) {
      case 1:
        return AppColors.classicInfo(isDark);
      case 2:
        return AppColors.classicWarning(isDark);
      case 3:
        return AppColors.classicWarning(isDark);
      case 4:
        return AppColors.classicSuccess(isDark);
      case 5:
        return AppColors.classicError(isDark);
      case 6:
        return AppStatus.editPending;
      default:
        return AppColors.neutral;
    }
  }

  Color _getPriorityColor(int priority, bool isDark) {
    switch (priority) {
      case 1:
        return AppColors.classicError(isDark);
      case 2:
        return AppColors.classicWarning(isDark);
      case 3:
        return AppStatus.overdue;
      case 4:
        return AppColors.classicSuccess(isDark);
      default:
        return AppColors.neutral;
    }
  }

  String _formatArabicDate(DateTime? date) {
    if (date == null) return '-';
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
}

class _InfoCell {
  final IconData icon;
  final String label;
  final String value;
  final bool ltr;
  final bool wide;

  const _InfoCell(
    this.icon,
    this.label,
    this.value, {
    this.ltr = false,
    this.wide = false,
  });
}

/// ظهور مقيد للكروت: تلاشٍ وانزلاق خفيف لأول عناصر فقط.
class _Reveal extends StatelessWidget {
  final int index;
  final Widget child;

  const _Reveal({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    if (index >= 8) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 280 + index * 45),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
