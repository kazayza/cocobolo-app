import 'dart:convert';
import '../../widgets/app_snackbar.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../constants.dart';
import '../../features/home/widgets/staggered_reveal.dart';
import '../../services/app_colors.dart';
import '../../services/app_haptics.dart';
import '../../services/design_tokens.dart';
import '../../widgets/design_kit.dart';
import '../../services/inventory_service.dart';
import '../../services/theme_service.dart';
import '../../core/auth/session_service.dart';

import '../../widgets/app_drawer.dart';
class WarehousesScreen extends StatefulWidget {
  final int userId;
  final String username;

  const WarehousesScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<WarehousesScreen> createState() => _WarehousesScreenState();
}

class _WarehousesScreenState extends State<WarehousesScreen> {
  final _searchController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<dynamic> _warehouses = [];
  List<dynamic> _branches = [];
  int? _branchFilter;
  String _statusFilter = 'all';

  bool get _isDark => ThemeService().isDarkMode;

  List<Map<String, dynamic>> get _filtered {
    final query = _searchController.text.trim().toLowerCase();
    return _warehouses
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((warehouse) {
          final active = warehouse['IsActive'] == true ||
              warehouse['IsActive'] == 1;
          if (_statusFilter == 'active' && !active) return false;
          if (_statusFilter == 'inactive' && active) return false;
          if (_branchFilter != null &&
              (warehouse['BranchId'] ?? warehouse['BranchID']) !=
                  _branchFilter) {
            return false;
          }
          if (query.isEmpty) return true;
          return [
            warehouse['WarehouseName'],
            warehouse['Location'],
            warehouse['BranchNameAr'],
            warehouse['Notes'],
          ].join(' ').toLowerCase().contains(query);
        })
        .toList();
  }

  int get _activeCount => _warehouses
      .where((w) => w['IsActive'] == true || w['IsActive'] == 1)
      .length;
  int get _inactiveCount => _warehouses.length - _activeCount;
  int get _productsCount => _warehouses.fold(
        0,
        (sum, w) => sum + _int(w['ProductsCount']),
      );
  int get _totalQuantity => _warehouses.fold(
        0,
        (sum, w) => sum + _int(w['TotalQuantity']),
      );

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _int(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<List<dynamic>>([
        InventoryService.getAllWarehouses(),
        InventoryService.getBranches(),
      ]);
      if (!mounted) return;
      setState(() {
        _warehouses = results[0];
        _branches = results[1];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  String _branchName(Map<String, dynamic> warehouse) {
    final direct = warehouse['BranchNameAr'] ?? warehouse['BranchName'];
    if (direct != null && direct.toString().trim().isNotEmpty) {
      return direct.toString();
    }
    final branchId = warehouse['BranchId'] ?? warehouse['BranchID'];
    if (branchId == null) return 'غير مرتبط بفرع';
    final branch = _branches.cast<dynamic>().firstWhere(
          (b) => (b['BranchId'] ?? b['BranchID']) == branchId,
          orElse: () => null,
        );
    return branch == null
        ? 'غير مرتبط بفرع'
        : '${branch['BranchNameAr'] ?? branch['BranchName'] ?? ''}';
  }


  Future<void> _showEditor({Map<String, dynamic>? warehouse}) async {
    final nameController = TextEditingController(
      text: warehouse?['WarehouseName']?.toString() ?? '',
    );
    final locationController = TextEditingController(
      text: warehouse?['Location']?.toString() ?? '',
    );
    final notesController = TextEditingController(
      text: warehouse?['Notes']?.toString() ?? '',
    );
    int? branchId = warehouse?['BranchId'] ?? warehouse?['BranchID'];
    bool active = warehouse == null ||
        warehouse['IsActive'] == true ||
        warehouse['IsActive'] == 1;

    String branchLabel() {
      for (final branch in _branches) {
        if ((branch['BranchId'] ?? branch['BranchID']) == branchId) {
          return '${branch['BranchNameAr'] ?? branch['BranchName'] ?? ''}';
        }
      }
      return 'بدون فرع';
    }

    // ورقة إضافة/تعديل منسقة بشريط حفظ ثابت أسفلها (لا حوار ضيق)
    final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) {
          final maxHeight = MediaQuery.sizeOf(context).height * 0.92;
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Container(
              constraints: BoxConstraints(maxHeight: maxHeight),
              decoration: BoxDecoration(
                color: AppColors.classicCard(_isDark),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 44,
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.classicBorder(_isDark),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.gold.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color:
                                      AppColors.gold.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Icon(
                                warehouse == null
                                    ? Icons.add_business_rounded
                                    : Icons.edit_location_alt_rounded,
                                color: AppColors.classicGold(_isDark),
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Text(
                                warehouse == null
                                    ? 'إضافة مخزن جديد'
                                    : 'تعديل المخزن',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.classicText(_isDark),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: nameController,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.classicText(_isDark),
                            ),
                            decoration: inventoryInputDecoration(
                              context,
                              label: 'اسم المخزن *',
                              icon: Icons.warehouse_rounded,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _PickField(
                            label: 'الفرع',
                            value: branchLabel(),
                            icon: Icons.business_rounded,
                            isDark: _isDark,
                            onTap: () {
                              AppHaptics.tap();
                              _showPickSheet<int?>(
                                context,
                                isDark: _isDark,
                                title: 'الفرع',
                                options: [
                                  (null, 'بدون فرع'),
                                  ..._branches.map(
                                    (branch) => (
                                      (branch['BranchId'] ??
                                              branch['BranchID'])
                                          as int?,
                                      '${branch['BranchNameAr'] ?? branch['BranchName'] ?? ''}',
                                    ),
                                  ),
                                ],
                                current: branchId,
                                onSelected: (value) {
                                  setModalState(() => branchId = value);
                                },
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: locationController,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.classicText(_isDark),
                            ),
                            decoration: inventoryInputDecoration(
                              context,
                              label: 'الموقع',
                              icon: Icons.location_on_outlined,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: notesController,
                            minLines: 2,
                            maxLines: 4,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.classicText(_isDark),
                            ),
                            decoration: inventoryInputDecoration(
                              context,
                              label: 'ملاحظات',
                              icon: Icons.notes_rounded,
                            ),
                          ),
                          if (warehouse != null) ...[
                            const SizedBox(height: 8),
                            SwitchListTile.adaptive(
                              value: active,
                              contentPadding: EdgeInsets.zero,
                              activeThumbColor: AppColors.gold,
                              title: Text(
                                'المخزن نشط',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.classicText(_isDark),
                                ),
                              ),
                              subtitle: Text(
                                'المخازن غير النشطة لا تظهر في عمليات الحركة الجديدة.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.classicText2(_isDark),
                                ),
                              ),
                              onChanged: (value) {
                                AppHaptics.selection();
                                setModalState(() => active = value);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  // شريط حفظ ثابت
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.classicCard(_isDark),
                      border: Border(
                        top: BorderSide(
                          color: AppColors.classicBorder(_isDark),
                        ),
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor:
                                      AppColors.classicText2(_isDark),
                                  side: BorderSide(
                                    color: AppColors.classicBorder(_isDark),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                ),
                                onPressed: () {
                                  AppHaptics.tap();
                                  Navigator.pop(sheetContext, false);
                                },
                                child: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'إلغاء',
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.gold,
                                  foregroundColor: AppColors.navy,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                ),
                                onPressed: () {
                                  if (nameController.text.trim().isEmpty) {
                                    return;
                                  }
                                  AppHaptics.tap();
                                  Navigator.pop(sheetContext, true);
                                },
                                icon: const Icon(Icons.save_rounded, size: 17),
                                label: Flexible(child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    warehouse == null
                                        ? 'إضافة المخزن'
                                        : 'حفظ التعديلات',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                )),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (save != true) {
      nameController.dispose();
      locationController.dispose();
      notesController.dispose();
      return;
    }

    setState(() => _saving = true);
    try {
      final body = jsonEncode({
        'warehouseName': nameController.text.trim(),
        'location': locationController.text.trim(),
        'notes': notesController.text.trim(),
        'branchId': branchId,
        'isActive': active,
        'createdBy': widget.username,
      });
      final id = warehouse?['WarehouseID'] ?? warehouse?['WarehouseId'];
      final response = warehouse == null
          ? await http.post(
              Uri.parse('$baseUrl/api/inventory/warehouses'),
              headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
              body: body,
            )
          : await http.put(
              Uri.parse('$baseUrl/api/inventory/warehouses/$id'),
              headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
              body: body,
            );
      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] != true) {
        throw InventoryApiException(
          decoded['message']?.toString() ?? 'فشل حفظ بيانات المخزن',
          statusCode: response.statusCode,
        );
      }
      if (!mounted) return;
      AppSnackbar.show(context, warehouse == null
                ? 'تمت إضافة المخزن بنجاح'
                : 'تم حفظ تعديلات المخزن', type: AppSnackType.success);
      await _loadData();
    } catch (error) {
      if (mounted) {
        AppSnackbar.show(context, error.toString(), type: AppSnackType.error);
      }
    } finally {
      nameController.dispose();
      locationController.dispose();
      notesController.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  void _resetFilters() {
    setState(() {
      _branchFilter = null;
      _statusFilter = 'all';
      _searchController.clear();
    });
  }


  String get _branchFilterLabel {
    for (final branch in _branches) {
      if ((branch['BranchId'] ?? branch['BranchID']) == _branchFilter) {
        return '${branch['BranchNameAr'] ?? branch['BranchName'] ?? ''}';
      }
    }
    return 'كل الفروع';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final filtered = _filtered;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_Warehouses'),
        backgroundColor: AppColors.classicBg(isDark),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.gold,
          foregroundColor: AppColors.navy,
          onPressed: _saving
              ? null
              : () {
                  AppHaptics.tap();
                  _showEditor();
                },
          icon: const Icon(Icons.add_business_rounded),
          label: Flexible(child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'مخزن جديد',
              maxLines: 1,
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          )),
        ),
        body: RefreshIndicator(
          color: AppColors.gold,
          onRefresh: _loadData,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: StaggeredReveal(index: 0, child: _buildHeader(isDark)),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      StaggeredReveal(
                        index: 1,
                        child: _buildFilterSection(isDark),
                      ),
                      const SizedBox(height: 14),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.only(top: 40),
                          child: AppLoading(),
                        )
                      else if (_error != null)
                        InventorySection(
                          title: 'تعذر تحميل المخازن',
                          subtitle: _error,
                          icon: Icons.error_outline_rounded,
                          color: AppColors.error,
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.gold,
                                foregroundColor: AppColors.navy,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () {
                                AppHaptics.tap();
                                _loadData();
                              },
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: Flexible(child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'إعادة المحاولة',
                                  maxLines: 1,
                                  style:
                                      TextStyle(fontWeight: FontWeight.w900),
                                ),
                              )),
                            ),
                          ),
                        )
                      else if (filtered.isEmpty)
                        InventorySection(
                          title: 'لا توجد مخازن مطابقة',
                          subtitle: _warehouses.isEmpty
                              ? 'لم يرجع الخادم أي مخازن. راجع الاتصال أو أضف مخزنًا جديدًا.'
                              : 'غيّر البحث أو الفلاتر الحالية.',
                          icon: Icons.warehouse_outlined,
                          color: AppColors.gold,
                          child: const SizedBox.shrink(),
                        )
                      else ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'المخازن المسجلة',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.classicText(isDark),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${filtered.length} مخزن',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.classicGold(isDark),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        for (var i = 0; i < filtered.length; i++)
                          StaggeredReveal(
                            index: i > 3 ? 5 : i + 2,
                            child: _WarehouseCard(
                              warehouse: filtered[i],
                              branchName: _branchName(filtered[i]),
                              isDark: isDark,
                              onEdit: () => _showEditor(
                                warehouse: filtered[i],
                              ),
                            ),
                          ),
                      ],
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

  // ── الهيدر الكحلي المدمج: بلاطات الحالة هي فلتر الحالة نفسه ──
  Widget _buildHeader(bool isDark) {
    final topPad = MediaQuery.of(context).padding.top;
    return Container(
      padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppDrawerMenuButton(color: Colors.white),
              Expanded(
                child: Column(
                  children: [
                    const Text(
                      'إدارة المخازن',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Container(
                      width: 34,
                      height: 3,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'راجع مواقع التخزين وحالتها والأرصدة المسجلة داخل كل مخزن.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
              Tooltip(
                message: 'تحديث',
                child: GestureDetector(
                  onTap: _loading
                      ? null
                      : () {
                          AppHaptics.tap();
                          _loadData();
                        },
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border:
                          Border.all(color: Colors.white.withValues(alpha: 0.35)),
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                    child: const Icon(
                      Icons.refresh_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _statusTile(
                  value: 'all',
                  label: 'إجمالي المخازن',
                  count: _warehouses.length,
                  icon: Icons.warehouse_rounded,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _statusTile(
                  value: 'active',
                  label: 'نشط',
                  count: _activeCount,
                  icon: Icons.check_circle_rounded,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _statusTile(
                  value: 'inactive',
                  label: 'متوقف',
                  count: _inactiveCount,
                  icon: Icons.pause_circle_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '$_productsCount صنف برصيد • $_totalQuantity إجمالي الوحدات',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _statusTile({
    required String value,
    required String label,
    required int count,
    required IconData icon,
  }) {
    final selected = _statusFilter == value;
    return GestureDetector(
      onTap: () {
        AppHaptics.selection();
        setState(() => _statusFilter = value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.gold.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.gold
                : Colors.white.withValues(alpha: 0.14),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: AppColors.goldLight),
                const SizedBox(width: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: selected ? Colors.white : Colors.white70,
                        fontSize: 11,
                        fontWeight:
                            selected ? FontWeight.w900 : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Directionality(
              textDirection: ui.TextDirection.ltr,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$count',
                  maxLines: 1,
                  style: TextStyle(
                    color: selected ? AppColors.goldLight : Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterSection(bool isDark) {
    final scaler = MediaQuery.textScalerOf(context).scale(1);
    final branch = _PickField(
      label: 'الفرع',
      value: _branchFilterLabel,
      icon: Icons.business_rounded,
      isDark: isDark,
      onTap: () {
        AppHaptics.tap();
        _showPickSheet<int?>(
          context,
          isDark: isDark,
          title: 'الفرع',
          options: [
            (null, 'كل الفروع'),
            ..._branches.map(
              (b) => (
                (b['BranchId'] ?? b['BranchID']) as int?,
                '${b['BranchNameAr'] ?? b['BranchName'] ?? ''}',
              ),
            ),
          ],
          current: _branchFilter,
          onSelected: (value) => setState(() => _branchFilter = value),
        );
      },
    );
    final reset = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.classicGold(isDark),
        side: BorderSide(
          color: AppColors.classicGold(isDark).withValues(alpha: 0.55),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
        ),
      ),
      onPressed: () {
        AppHaptics.tap();
        _resetFilters();
      },
      icon: const Icon(Icons.restart_alt_rounded, size: 16),
      label: Flexible(child: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'إعادة ضبط',
          maxLines: 1,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
      )),
    );
    return InventorySection(
      title: 'تصفية المخازن',
      subtitle: 'ابحث بالاسم أو الموقع وحدد الفرع والحالة.',
      icon: Icons.tune_rounded,
      color: AppColors.gold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.classicText(isDark),
              ),
              decoration: InputDecoration(
                hintText: 'بحث: اسم المخزن، الموقع أو الفرع',
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.classicHint(isDark),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AppColors.classicGold(isDark),
                  size: 20,
                ),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.classicText2(isDark),
                        ),
                        onPressed: () {
                          AppHaptics.selection();
                          _searchController.clear();
                          setState(() {});
                        },
                      ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 400 || scaler > 1.35) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    branch,
                    const SizedBox(height: 10),
                    reset,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: branch),
                  const SizedBox(width: 10),
                  reset,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _WarehouseCard extends StatelessWidget {
  final Map<String, dynamic> warehouse;
  final String branchName;
  final bool isDark;
  final VoidCallback onEdit;

  const _WarehouseCard({
    required this.warehouse,
    required this.branchName,
    required this.isDark,
    required this.onEdit,
  });

  int _int(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  @override
  Widget build(BuildContext context) {
    final active =
        warehouse['IsActive'] == true || warehouse['IsActive'] == 1;
    final location = '${warehouse['Location'] ?? ''}'.trim();
    final notes = '${warehouse['Notes'] ?? ''}'.trim();
    final cells = <(IconData, String, String, bool)>[
      (Icons.business_rounded, 'الفرع', branchName, false),
      if (location.isNotEmpty)
        (Icons.location_on_outlined, 'الموقع', location, false),
      (
        Icons.category_outlined,
        'أصناف برصيد',
        '${_int(warehouse['ProductsCount'])} صنف',
        true,
      ),
      (
        Icons.inventory_2_outlined,
        'إجمالي الوحدات',
        '${_int(warehouse['TotalQuantity'])} وحدة',
        true,
      ),
      if (notes.isNotEmpty) (Icons.notes_rounded, 'ملاحظات', notes, false),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.classicBorder(isDark)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: AppColors.gold),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppColors.gold.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.gold.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Icon(
                              Icons.warehouse_rounded,
                              color: AppColors.classicGold(isDark),
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              '${warehouse['WarehouseName'] ?? 'مخزن بدون اسم'}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: AppColors.classicText(isDark),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: StatusBadge(
                            label: active ? 'نشط' : 'متوقف',
                            color: active
                                ? AppColors.success
                                : AppColors.error,
                            small: true,
                          )),
                        ],
                      ),
                      const SizedBox(height: 11),
                      Divider(
                        height: 1,
                        color: AppColors.classicBorder(isDark),
                      ),
                      const SizedBox(height: 11),
                      _infoGrid(cells, isDark),
                      const SizedBox(height: 13),
                      // إجراء تعديل موسوم (لا أيقونة وحدها) — لا حذف
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.classicGold(isDark),
                          side: BorderSide(
                            color: AppColors.classicGold(isDark)
                                .withValues(alpha: 0.55),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          AppHaptics.tap();
                          onEdit();
                        },
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        label: Flexible(child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'تعديل المخزن',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        )),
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

  Widget _infoGrid(
    List<(IconData, String, String, bool)> cells,
    bool isDark,
  ) {
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 2) {
      final pair = cells.skip(i).take(2).toList();
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _infoCell(pair[0], isDark)),
              if (pair.length == 2) ...[
                VerticalDivider(
                  width: 22,
                  thickness: 1,
                  color: AppColors.classicBorder(isDark),
                ),
                Expanded(child: _infoCell(pair[1], isDark)),
              ] else
                const Spacer(),
            ],
          ),
        ),
      );
      if (i + 2 < cells.length) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Divider(height: 1, color: AppColors.classicBorder(isDark)),
          ),
        );
      }
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }

  Widget _infoCell((IconData, String, String, bool) cell, bool isDark) {
    final (icon, label, value, ltr) = cell;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.classicText2(isDark)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.classicHint(isDark),
                ),
              ),
              const SizedBox(height: 2),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Directionality(
                  textDirection: ltr ? ui.TextDirection.ltr : ui.TextDirection.rtl,
                  child: Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── حقل اختيار بورقة بحث (بديل القوائم المنسدلة الضيقة) ──
class _PickField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool isDark;
  final VoidCallback? onTap;

  const _PickField({
    required this.label,
    required this.value,
    required this.icon,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 19, color: AppColors.classicGold(isDark)),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.classicText2(isDark),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: AppColors.classicText2(isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showPickSheet<T>(
  BuildContext context, {
  required bool isDark,
  required String title,
  required List<(T, String)> options,
  required T current,
  required ValueChanged<T> onSelected,
}) {
  final searchCtrl = TextEditingController();
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final q = searchCtrl.text.trim();
        final visible = q.isEmpty
            ? options
            : options.where((o) => o.$2.contains(q)).toList();
        return Container(
          decoration: BoxDecoration(
            color: AppColors.classicCard(isDark),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.classicBorder(isDark),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: TextField(
                  controller: searchCtrl,
                  onChanged: (_) => setSheetState(() {}),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.classicText(isDark),
                  ),
                  decoration: InputDecoration(
                    hintText: 'ابحث في الخيارات...',
                    hintStyle: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.classicHint(isDark),
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: AppColors.classicGold(isDark),
                      size: 20,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'لا توجد خيارات مطابقة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.classicHint(isDark),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: visible.length,
                    itemBuilder: (_, i) {
                      final (value, label) = visible[i];
                      final selected = value == current;
                      return ListTile(
                        title: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight:
                                selected ? FontWeight.w900 : FontWeight.w600,
                            color: AppColors.classicText(isDark),
                          ),
                        ),
                        trailing: selected
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.classicGold(isDark),
                                size: 20,
                              )
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        onTap: () {
                          AppHaptics.selection();
                          Navigator.pop(ctx);
                          onSelected(value);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    ),
  ).whenComplete(searchCtrl.dispose);
}
