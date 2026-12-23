import 'package:flutter/material.dart';

import '../../core/arabic_search.dart';
import '../../services/app_colors.dart';
import '../../services/misc_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'misc_common.dart';

/// كتالوج الصلاحيات ونسخها بين المستخدمين — مرآة
/// Admin/Permissions و«نسخ من مستخدم» في ManagePermissions.
class PermissionsCatalogScreen extends StatefulWidget {
  final int userId;
  final String username;

  const PermissionsCatalogScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<PermissionsCatalogScreen> createState() =>
      _PermissionsCatalogScreenState();
}

class _PermissionsCatalogScreenState
    extends State<PermissionsCatalogScreen> {
  final MiscService _service = MiscService.instance;
  final TextEditingController _search = TextEditingController();

  String _tab = 'catalog';
  String? _category;
  bool _loading = true;
  String? _error;
  bool _busy = false;

  List<Map<String, dynamic>> _permissions = [];
  List<Map<String, dynamic>> _users = [];
  int? _sourceUserId;
  int? _targetUserId;

  static const Map<String, String> _categoryText = {
    'Administration': 'الإدارة',
    'Forms': 'الشاشات',
    'Reports': 'التقارير',
    'Settings': 'الإعدادات',
  };

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.permissionsCatalog(),
        _service.adminUsers(),
      ]);
      if (!mounted) return;
      setState(() {
        _permissions = results[0];
        _users = results[1];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  List<String> get _categories {
    final values = <String>{
      ..._categoryText.keys,
      for (final permission in _permissions)
        if (xStr(permission['category']).isNotEmpty)
          xStr(permission['category']),
    }.toList()
      ..sort();
    return values;
  }

  List<Map<String, dynamic>> get _visible {
    final q = _search.text.trim();
    return _permissions.where((permission) {
      if (_category != null &&
          xStr(permission['category']) != _category) {
        return false;
      }
      if (q.isEmpty) return true;
      return containsArabic(xStr(permission['permissionName']), q) ||
          containsArabic(xStr(permission['formName']), q) ||
          containsArabic(xStr(permission['description']), q) ||
          containsArabic(xStr(permission['category']), q);
    }).toList();
  }

  String _userLabel(Map<String, dynamic> user) {
    final name = xStr(user['fullName']).isNotEmpty
        ? xStr(user['fullName'])
        : xStr(user['username'], 'مستخدم');
    final username = xStr(user['username']);
    return username.isEmpty || username == name
        ? name
        : '$name ($username)';
  }

  int _userId(Map<String, dynamic> user) =>
      xInt(user['userId'] ?? user['id'] ?? user['UserID']);

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.permissionsCatalog),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: xAppBar(
        context,
        title: 'كتالوج الصلاحيات',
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
              icon: Icons.admin_panel_settings_rounded,
              title: 'الصلاحيات ونسخها',
              subtitle: _loading
                  ? 'جارٍ تحميل الكتالوج…'
                  : '${_permissions.length} صلاحية — ${_users.length} مستخدم',
            ),
            const SizedBox(height: 12),
            XSegmented(
              options: const [
                ('catalog', 'الكتالوج', Icons.list_alt_rounded),
                ('copy', 'نسخ الصلاحيات', Icons.content_copy_rounded),
              ],
              value: _tab,
              onChanged: (value) => setState(() => _tab = value),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل الصلاحيات…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (_tab == 'catalog')
              ..._catalogBody(isDark)
            else
              _copyBody(isDark),
          ],
        ),
      ),
      floatingActionButton: _tab == 'catalog'
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              icon: const Icon(Icons.add_moderator_rounded),
              label: Text(
                'صلاحية جديدة',
                style: xStyle(size: 13.5, weight: FontWeight.w800),
              ),
              onPressed: _busy ? null : () => _permissionSheet(),
            )
          : null,
    );
  }

  List<Widget> _catalogBody(bool isDark) {
    return [
      AppSearchField(
        controller: _search,
        hint: 'ابحث باسم الصلاحية أو الشاشة أو الوصف',
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            XChip(
              label: 'كل الفئات',
              active: _category == null,
              onTap: () => setState(() => _category = null),
            ),
            for (final category in _categories) ...[
              const SizedBox(width: 8),
              XChip(
                label: _categoryText[category] ?? category,
                active: _category == category,
                onTap: () => setState(() => _category = category),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (_visible.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: AppEmpty(
            message: 'لا توجد صلاحيات مطابقة',
            hint: 'جرّب تغيير البحث أو الفئة',
            icon: Icons.admin_panel_settings_rounded,
            onRefresh: _load,
          ),
        )
      else
        for (final permission in _visible) ...[
          _permissionCard(permission, isDark),
          const SizedBox(height: 10),
        ],
    ];
  }

  Widget _permissionCard(Map<String, dynamic> permission, bool isDark) {
    final category = xStr(permission['category']);
    return xCard(
      context,
      onTap: () => _permissionSheet(existing: permission),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  xStr(permission['permissionName'], 'صلاحية'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: xStyle(
                    size: 14.5,
                    weight: FontWeight.w800,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
              StatusBadge(
                label: _categoryText[category] ?? category,
                color: AppColors.classicInfo(isDark),
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          xInfoLine(
            context,
            icon: Icons.web_asset_rounded,
            label: 'الشاشة',
            value: xStr(permission['formName'], '—'),
          ),
          if (xStr(permission['description']).isNotEmpty)
            xInfoLine(
              context,
              icon: Icons.description_rounded,
              label: 'الوصف',
              value: xStr(permission['description']),
            ),
          xInfoLine(
            context,
            icon: Icons.people_rounded,
            label: 'مستخدمون مرتبطون',
            value: '${xInt(permission['usersCount'])} مستخدم',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: XActionButton(
                  label: 'تعديل',
                  icon: Icons.edit_rounded,
                  color: AppColors.classicGold(isDark),
                  busy: _busy,
                  onTap: () => _permissionSheet(existing: permission),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: XActionButton(
                  label: 'حذف',
                  icon: Icons.delete_outline_rounded,
                  color: AppColors.classicError(isDark),
                  busy: _busy,
                  onTap: () => _deletePermission(permission),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _copyBody(bool isDark) {
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          xSectionTitle(
            context,
            title: 'نسخ صلاحيات مستخدم إلى آخر',
            icon: Icons.content_copy_rounded,
          ),
          const SizedBox(height: 8),
          Text(
            'النسخ يستبدل صلاحيات المستخدم الهدف بالكامل بصلاحيات '
            'المصدر، كما «نسخ واستبدال» في الويب. لا تُدمج الصلاحيات.',
            style: xStyle(
              size: 12.5,
              color: AppColors.classicText2(isDark),
              height: 1.7,
            ),
          ),
          const SizedBox(height: 14),
          XDropdown(
            label: 'المستخدم المصدر',
            value: _sourceUserId?.toString(),
            hint: 'اختر من تُنسخ صلاحياته',
            options: [
              for (final user in _users)
                ('${_userId(user)}', _userLabel(user)),
            ],
            onChanged: (value) =>
                setState(() => _sourceUserId = int.tryParse(value ?? '')),
          ),
          const SizedBox(height: 12),
          XDropdown(
            label: 'المستخدم الهدف',
            value: _targetUserId?.toString(),
            hint: 'اختر من ستُستبدل صلاحياته',
            options: [
              for (final user in _users)
                ('${_userId(user)}', _userLabel(user)),
            ],
            onChanged: (value) =>
                setState(() => _targetUserId = int.tryParse(value ?? '')),
          ),
          const SizedBox(height: 16),
          GoldButton(
            label: 'نسخ واستبدال الصلاحيات',
            icon: Icons.content_copy_rounded,
            onPressed: _busy ? null : _copyPermissions,
          ),
        ],
      ),
    );
  }

  Future<void> _copyPermissions() async {
    if (_sourceUserId == null || _targetUserId == null) {
      xSnack(context, 'اختر المستخدم المصدر والهدف', error: true);
      return;
    }
    if (_sourceUserId == _targetUserId) {
      xSnack(context, 'المصدر والهدف هما نفس المستخدم', error: true);
      return;
    }
    final source = _users
        .where((user) => _userId(user) == _sourceUserId)
        .map(_userLabel)
        .firstOrNull;
    final target = _users
        .where((user) => _userId(user) == _targetUserId)
        .map(_userLabel)
        .firstOrNull;
    final confirmed = await xConfirm(
      context,
      title: 'استبدال الصلاحيات بالكامل',
      message:
          'ستُحذف صلاحيات «${target ?? 'الهدف'}» الحالية وتُستبدل '
          'بصلاحيات «${source ?? 'المصدر'}». هذا إجراء لا يمكن التراجع عنه من هنا.',
      confirmLabel: 'نسخ واستبدال',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _service.copyUserPermissions(
        targetUserId: _targetUserId!,
        sourceUserId: _sourceUserId!,
      );
      if (!mounted) return;
      xSnack(
        context,
        '${xStr(result['message'], 'تم نسخ الصلاحيات')}'
        '${result['copied'] == null ? '' : ' (${xInt(result['copied'])})'}',
      );
      await _load();
    } catch (e) {
      if (mounted) xSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _permissionSheet({
    Map<String, dynamic>? existing,
  }) async {
    final name = TextEditingController(
      text: xStr(existing?['permissionName']),
    );
    final formName = TextEditingController(
      text: xStr(existing?['formName']),
    );
    final description = TextEditingController(
      text: xStr(existing?['description']),
    );
    var category = xStr(existing?['category'], 'Forms');
    if (category.isEmpty) category = 'Forms';
    var saving = false;

    await xSheet<void>(
      context,
      title: existing == null ? 'صلاحية جديدة' : 'تعديل الصلاحية',
      body: (setSheet) {
        final categories = <String>{
          ..._categories,
          category,
        }.toList()
          ..sort();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            XTextField(
              label: 'اسم الصلاحية',
              controller: name,
              requiredMark: true,
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'اسم الشاشة',
              controller: formName,
              requiredMark: true,
              hint: 'مثال: frm_Products',
            ),
            const SizedBox(height: 12),
            XDropdown(
              label: 'الفئة',
              value: category,
              options: [
                for (final value in categories)
                  (value, _categoryText[value] ?? value),
              ],
              onChanged: (value) =>
                  setSheet(() => category = value ?? 'Forms'),
            ),
            const SizedBox(height: 12),
            XTextField(
              label: 'الوصف',
              controller: description,
              maxLines: 3,
            ),
            const SizedBox(height: 14),
            GoldButton(
              label: existing == null ? 'إضافة الصلاحية' : 'حفظ الصلاحية',
              icon: Icons.save_rounded,
              onPressed: saving
                  ? null
                  : () async {
                      if (name.text.trim().isEmpty ||
                          formName.text.trim().isEmpty ||
                          category.trim().isEmpty) {
                        xSnack(
                          context,
                          'اسم الصلاحية واسم الشاشة والفئة مطلوبة.',
                          error: true,
                        );
                        return;
                      }
                      setSheet(() => saving = true);
                      setState(() => _busy = true);
                      try {
                        final body = <String, dynamic>{
                          'permissionName': name.text.trim(),
                          'formName': formName.text.trim(),
                          'category': category,
                          'description': description.text.trim(),
                        };
                        final result = existing == null
                            ? await _service.createPermission(body)
                            : await _service.updatePermission(
                                xInt(existing['permissionId']),
                                body,
                              );
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        xSnack(
                          context,
                          xStr(result['message'], 'تم حفظ الصلاحية'),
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

  Future<void> _deletePermission(Map<String, dynamic> permission) async {
    final usersCount = xInt(permission['usersCount']);
    final confirmed = await xConfirm(
      context,
      title: 'حذف الصلاحية',
      message: usersCount > 0
          ? 'هذه الصلاحية مرتبطة بـ $usersCount مستخدم، وسيرفض الخادم '
              'حذفها حتى إزالة الربط أولًا من شاشة ربط الصلاحيات.'
          : 'سيُحذف «${xStr(permission['permissionName'])}» من كتالوج الصلاحيات.',
      confirmLabel: 'حذف الصلاحية',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _service.deletePermission(
        xInt(permission['permissionId']),
      );
      if (!mounted) return;
      xSnack(context, xStr(result['message'], 'تم حذف الصلاحية'));
      await _load();
    } catch (e) {
      if (mounted) xSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
