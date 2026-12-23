import 'package:flutter/material.dart';

import '../../core/arabic_search.dart';
import '../../services/app_colors.dart';
import '../../services/misc_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'misc_common.dart';

/// الفروع وبيانات الشركة — مرآة Admin/Branches وCompanyInfoPage.
/// الفروع للمدير فقط، وبيانات الشركة ببوابة frm_CompanyInfo
/// أو بوابة الأدوار القائمة في API.
class BranchesCompanyScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// تبويب يُفتح أولًا: branches أو company.
  final String initialTab;

  const BranchesCompanyScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialTab = 'branches',
  });

  @override
  State<BranchesCompanyScreen> createState() =>
      _BranchesCompanyScreenState();
}

class _BranchesCompanyScreenState extends State<BranchesCompanyScreen> {
  final MiscService _service = MiscService.instance;
  final PermissionService _permissions = PermissionService();
  final TextEditingController _search = TextEditingController();

  late String _tab;
  bool _loading = true;
  String? _error;
  bool _busy = false;

  List<Map<String, dynamic>> _branches = [];
  List<Map<String, dynamic>> _managers = [];
  Map<String, dynamic> _company = {};

  final TextEditingController _companyName = TextEditingController();
  final TextEditingController _website = TextEditingController();
  final TextEditingController _phone1 = TextEditingController();
  final TextEditingController _phone2 = TextEditingController();
  final TextEditingController _salesEmail = TextEditingController();
  final TextEditingController _infoEmail = TextEditingController();
  final TextEditingController _tocDropBox = TextEditingController();
  final TextEditingController _currentVersion = TextEditingController();
  final TextEditingController _address = TextEditingController();

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _canBranches => _permissions.canManageBranches;
  bool get _canCompany => _permissions.canViewCompanyInfo;
  bool get _canEditCompany => _permissions.canEditCompanyInfo;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab == 'company' ? 'company' : 'branches';
    if (_tab == 'branches' && !_canBranches && _canCompany) {
      _tab = 'company';
    }
    if (_tab == 'company' && !_canCompany && _canBranches) {
      _tab = 'branches';
    }
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _companyName.dispose();
    _website.dispose();
    _phone1.dispose();
    _phone2.dispose();
    _salesEmail.dispose();
    _infoEmail.dispose();
    _tocDropBox.dispose();
    _currentVersion.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_canBranches) {
        final data = await _service.branches();
        _branches = xList(data['branches']);
        _managers = xList(data['managers']);
      }
      if (_canCompany) {
        _company = await _service.companyInfo();
        _companyName.text = xStr(_company['CompanyName']);
        _website.text = xStr(_company['Website']);
        _phone1.text = xStr(_company['Phone1']);
        _phone2.text = xStr(_company['Phone2']);
        _salesEmail.text = xStr(_company['SalesEmail']);
        _infoEmail.text = xStr(_company['InfoEmail']);
        _tocDropBox.text = xStr(_company['TocDropBox']);
        _currentVersion.text = xStr(_company['CurrentVersion']);
        _address.text = xStr(_company['Address']);
      }
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  List<Map<String, dynamic>> get _visibleBranches {
    final q = _search.text.trim();
    if (q.isEmpty) return _branches;
    return _branches.where((branch) {
      return containsArabic(xStr(branch['BranchNameAr']), q) ||
          containsArabic(xStr(branch['BranchNameEn']), q) ||
          containsArabic(xStr(branch['BranchCode']), q) ||
          containsArabic(xStr(branch['Phone']), q) ||
          containsArabic(xStr(branch['ManagerEmployeeName']), q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final activeCount =
        _branches.where((b) => xBool(b['IsActive'])).length;
    return Scaffold(
      drawer: buildAppDrawer(
        currentRoute: _tab == 'company'
            ? FormNames.companyInfo
            : FormNames.branches,
      ),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: xAppBar(
        context,
        title: 'الفروع وبيانات الشركة',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            xAnchor(
              icon: Icons.store_rounded,
              title: _tab == 'company'
                  ? xStr(_company['CompanyName'], 'بيانات الشركة')
                  : 'فروع الشركة',
              subtitle: _loading
                  ? 'جارٍ التحميل…'
                  : _tab == 'company'
                      ? 'بيانات الشركة كما تظهر في النظام والمطبوعات'
                      : '${_branches.length} فرع — $activeCount نشط',
            ),
            const SizedBox(height: 12),
            if (_canBranches && _canCompany) ...[
              XSegmented(
                options: const [
                  ('branches', 'الفروع', Icons.store_rounded),
                  ('company', 'بيانات الشركة', Icons.business_rounded),
                ],
                value: _tab,
                onChanged: (value) => setState(() => _tab = value),
              ),
              const SizedBox(height: 12),
            ],
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ التحميل…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (_tab == 'branches' && _canBranches)
              ..._branchesBody(isDark)
            else if (_tab == 'company' && _canCompany)
              _companyBody(isDark)
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: AppEmpty(
                  message: 'لا توجد صلاحية لعرض هذه الشاشة',
                  hint: 'اطلب الصلاحية من المدير',
                  icon: Icons.lock_rounded,
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: _tab == 'branches' && _canBranches
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              icon: const Icon(Icons.add_business_rounded),
              label: Text(
                'فرع جديد',
                style: xStyle(size: 13.5, weight: FontWeight.w800),
              ),
              onPressed: _busy ? null : () => _branchSheet(),
            )
          : null,
    );
  }

  List<Widget> _branchesBody(bool isDark) {
    final active =
        _branches.where((b) => xBool(b['IsActive'])).length;
    final inactive = _branches.length - active;
    return [
      Row(
        children: [
          Expanded(
            child: XStatTile(
              label: 'إجمالي الفروع',
              value: '${_branches.length}',
              icon: Icons.store_rounded,
              color: AppColors.classicGold(isDark),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: XStatTile(
              label: 'نشطة',
              value: '$active',
              icon: Icons.check_circle_rounded,
              color: AppColors.classicSuccess(isDark),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: XStatTile(
              label: 'معطلة',
              value: '$inactive',
              icon: Icons.block_rounded,
              color: AppColors.classicError(isDark),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      AppSearchField(
        controller: _search,
        hint: 'ابحث باسم الفرع أو الكود أو المدير',
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      if (_visibleBranches.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: AppEmpty(
            message: 'لا توجد فروع مطابقة',
            hint: 'جرّب تغيير البحث',
            icon: Icons.store_rounded,
            onRefresh: _load,
          ),
        )
      else
        for (final branch in _visibleBranches) ...[
          _branchCard(branch, isDark),
          const SizedBox(height: 10),
        ],
    ];
  }

  Widget _branchCard(Map<String, dynamic> branch, bool isDark) {
    final active = xBool(branch['IsActive']);
    return xCard(
      context,
      onTap: () => _branchSheet(existing: branch),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  xStr(branch['BranchNameAr'], 'فرع'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: xStyle(
                    size: 15,
                    weight: FontWeight.w800,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
              StatusBadge(
                label: active ? 'نشط' : 'معطل',
                color: active
                    ? AppColors.classicSuccess(isDark)
                    : AppColors.classicError(isDark),
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          xInfoLine(
            context,
            icon: Icons.qr_code_rounded,
            label: 'الكود',
            value: xStr(branch['BranchCode'], '—'),
          ),
          if (xStr(branch['BranchNameEn']).isNotEmpty)
            xInfoLine(
              context,
              icon: Icons.language_rounded,
              label: 'الاسم الإنجليزي',
              value: xStr(branch['BranchNameEn']),
            ),
          if (xStr(branch['ManagerEmployeeName']).isNotEmpty)
            xInfoLine(
              context,
              icon: Icons.badge_rounded,
              label: 'المدير',
              value: xStr(branch['ManagerEmployeeName']),
            ),
          if (xStr(branch['Phone']).isNotEmpty)
            xInfoLine(
              context,
              icon: Icons.phone_rounded,
              label: 'الهاتف',
              value: xStr(branch['Phone']),
            ),
          if (xStr(branch['Address']).isNotEmpty)
            xInfoLine(
              context,
              icon: Icons.location_on_rounded,
              label: 'العنوان',
              value: xStr(branch['Address']),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: XActionButton(
                  label: 'تعديل الفرع',
                  icon: Icons.edit_rounded,
                  color: AppColors.classicGold(isDark),
                  busy: _busy,
                  onTap: () => _branchSheet(existing: branch),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: XActionButton(
                  label: active ? 'تعطيل' : 'تفعيل',
                  icon: active
                      ? Icons.block_rounded
                      : Icons.check_circle_rounded,
                  color: active
                      ? AppColors.classicError(isDark)
                      : AppColors.classicSuccess(isDark),
                  busy: _busy,
                  onTap: () => _toggleBranch(branch),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _toggleBranch(Map<String, dynamic> branch) async {
    final active = xBool(branch['IsActive']);
    final confirmed = await xConfirm(
      context,
      title: active ? 'تعطيل الفرع' : 'تفعيل الفرع',
      message: active
          ? 'سيختفي «${xStr(branch['BranchNameAr'])}» من قوائم الفروع النشطة.'
          : 'سيظهر «${xStr(branch['BranchNameAr'])}» في قوائم الفروع النشطة.',
      confirmLabel: active ? 'تعطيل' : 'تفعيل',
      danger: active,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _service.toggleBranch(
        xInt(branch['BranchId']),
        !active,
      );
      if (!mounted) return;
      xSnack(context, xStr(result['message'], 'تم تحديث الفرع'));
      await _load();
    } catch (e) {
      if (mounted) xSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _branchSheet({Map<String, dynamic>? existing}) async {
    final code = TextEditingController(
      text: xStr(existing?['BranchCode']),
    );
    final nameAr = TextEditingController(
      text: xStr(existing?['BranchNameAr']),
    );
    final nameEn = TextEditingController(
      text: xStr(existing?['BranchNameEn']),
    );
    final phone = TextEditingController(
      text: xStr(existing?['Phone']),
    );
    final address = TextEditingController(
      text: xStr(existing?['Address']),
    );
    int? managerId = existing == null ||
            xInt(existing['ManagerEmployeeId']) == 0
        ? null
        : xInt(existing['ManagerEmployeeId']);
    var isActive = existing == null || xBool(existing['IsActive']);
    var saving = false;

    await xSheet<void>(
      context,
      title: existing == null ? 'فرع جديد' : 'تعديل الفرع',
      body: (setSheet) {
        final isDark = _isDark;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            XTextField(
              label: 'كود الفرع',
              controller: code,
              requiredMark: true,
              hint: 'يُحفظ بأحرف كبيرة كما في الويب',
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'اسم الفرع بالعربية',
              controller: nameAr,
              requiredMark: true,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'اسم الفرع بالإنجليزية',
              controller: nameEn,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'الهاتف',
              controller: phone,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'العنوان',
              controller: address,
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'مدير الفرع (اختياري)',
              value: managerId?.toString(),
              hint: 'بدون مدير',
              options: [
                for (final manager in _managers)
                  (
                    '${xInt(manager['EmployeeId'])}',
                    xStr(manager['FullName'], 'موظف'),
                  ),
              ],
              onChanged: (value) =>
                  setSheet(() => managerId = int.tryParse(value ?? '')),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              value: isActive,
              onChanged: (value) => setSheet(() => isActive = value),
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.gold,
              title: Text(
                'الفرع نشط',
                style: xStyle(
                  size: 13.5,
                  weight: FontWeight.w700,
                  color: AppColors.classicText(isDark),
                ),
              ),
            ),
            const SizedBox(height: 14),
            GoldButton(
              label: existing == null ? 'إضافة الفرع' : 'حفظ الفرع',
              icon: Icons.save_rounded,
              onPressed: saving
                  ? null
                  : () async {
                      if (code.text.trim().isEmpty ||
                          nameAr.text.trim().isEmpty) {
                        xSnack(
                          context,
                          'كود الفرع واسمه بالعربية مطلوبان',
                          error: true,
                        );
                        return;
                      }
                      setSheet(() => saving = true);
                      setState(() => _busy = true);
                      try {
                        final body = <String, dynamic>{
                          'branchCode': code.text.trim(),
                          'branchNameAr': nameAr.text.trim(),
                          'branchNameEn': nameEn.text.trim(),
                          'address': address.text.trim(),
                          'phone': phone.text.trim(),
                          'managerEmployeeId': managerId,
                          'isActive': isActive,
                        };
                        final result = existing == null
                            ? await _service.createBranch(body)
                            : await _service.updateBranch(
                                xInt(existing['BranchId']),
                                body,
                              );
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        xSnack(
                          context,
                          xStr(result['message'], 'تم حفظ الفرع'),
                        );
                        await _load();
                      } catch (e) {
                        if (context.mounted) {
                          xSnack(context, e.toString(), error: true);
                        }
                        setSheet(() => saving = false);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
            ),
          ],
        );
      },
    );
  }

  Widget _companyBody(bool isDark) {
    final readOnly = !_canEditCompany;
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          xSectionTitle(
            context,
            title: 'بيانات الشركة',
            icon: Icons.business_rounded,
          ),
          const SizedBox(height: 6),
          Text(
            readOnly
                ? 'عرض فقط؛ التحرير يحتاج صلاحية تعديل بيانات الشركة.'
                : 'الحقول نفسها في صفحة بيانات الشركة بالويب.',
            style: xStyle(
              size: 12,
              color: AppColors.classicText2(isDark),
              height: 1.6,
            ),
          ),
          const SizedBox(height: 14),
          XTextField(
            label: 'اسم الشركة',
            controller: _companyName,
            requiredMark: true,
            readOnly: readOnly,
          ),
          const SizedBox(height: 12),
          XTextField(
            label: 'الموقع الإلكتروني',
            controller: _website,
            keyboardType: TextInputType.url,
            readOnly: readOnly,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: XTextField(
                  label: 'هاتف 1',
                  controller: _phone1,
                  requiredMark: true,
                  keyboardType: TextInputType.phone,
                  readOnly: readOnly,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: XTextField(
                  label: 'هاتف 2',
                  controller: _phone2,
                  keyboardType: TextInputType.phone,
                  readOnly: readOnly,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          XTextField(
            label: 'بريد المبيعات',
            controller: _salesEmail,
            keyboardType: TextInputType.emailAddress,
            readOnly: readOnly,
          ),
          const SizedBox(height: 12),
          XTextField(
            label: 'بريد الاستفسارات',
            controller: _infoEmail,
            keyboardType: TextInputType.emailAddress,
            readOnly: readOnly,
          ),
          const SizedBox(height: 12),
          XTextField(
            label: 'رابط Dropbox للشروط والأحكام',
            controller: _tocDropBox,
            keyboardType: TextInputType.url,
            readOnly: readOnly,
          ),
          const SizedBox(height: 12),
          XTextField(
            label: 'إصدار النظام',
            controller: _currentVersion,
            readOnly: readOnly,
          ),
          const SizedBox(height: 12),
          XTextField(
            label: 'العنوان',
            controller: _address,
            requiredMark: true,
            maxLines: 3,
            readOnly: readOnly,
          ),
          if (xStr(_company['LogoPath']).isNotEmpty) ...[
            const SizedBox(height: 12),
            xInfoLine(
              context,
              icon: Icons.image_rounded,
              label: 'الشعار الحالي',
              value: xStr(_company['LogoPath']),
            ),
            Text(
              'رفع شعار جديد يبقى من الويب في هذه الجولة.',
              style: xStyle(
                size: 11.5,
                color: AppColors.classicHint(isDark),
              ),
            ),
          ],
          if (!readOnly) ...[
            const SizedBox(height: 16),
            GoldButton(
              label: 'حفظ بيانات الشركة',
              icon: Icons.save_rounded,
              onPressed: _busy ? null : _saveCompany,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _saveCompany() async {
    if (_companyName.text.trim().isEmpty ||
        _address.text.trim().isEmpty ||
        _phone1.text.trim().isEmpty) {
      xSnack(
        context,
        'اسم الشركة والعنوان وهاتف 1 مطلوبة',
        error: true,
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await _service.updateCompanyInfo({
        'companyName': _companyName.text.trim(),
        'address': _address.text.trim(),
        'phone1': _phone1.text.trim(),
        'phone2': _phone2.text.trim(),
        'salesEmail': _salesEmail.text.trim(),
        'infoEmail': _infoEmail.text.trim(),
        'website': _website.text.trim(),
        'tocDropBox': _tocDropBox.text.trim(),
        'currentVersion': _currentVersion.text.trim(),
      });
      if (!mounted) return;
      xSnack(context, xStr(result['message'], 'تم حفظ بيانات الشركة'));
      await _load();
    } catch (e) {
      if (mounted) xSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
