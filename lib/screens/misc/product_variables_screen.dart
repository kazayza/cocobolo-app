import 'package:flutter/material.dart';

import '../../core/arabic_search.dart';
import '../../services/app_colors.dart';
import '../../services/misc_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'misc_common.dart';

/// إدارة متغيرات المنتج — قوائم المواصفات وخياراتها،
/// مرآة Admin/ProductVariables في بلازور.
class ProductVariablesScreen extends StatefulWidget {
  final int userId;
  final String username;

  const ProductVariablesScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<ProductVariablesScreen> createState() =>
      _ProductVariablesScreenState();
}

class _ProductVariablesScreenState extends State<ProductVariablesScreen> {
  final MiscService _service = MiscService.instance;
  final TextEditingController _search = TextEditingController();
  final Set<int> _expanded = {};

  bool _loading = true;
  String? _error;
  bool _busy = false;
  List<Map<String, dynamic>> _lists = [];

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
      final lists = await _service.productVariableLists();
      if (!mounted) return;
      setState(() {
        _lists = lists;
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

  List<Map<String, dynamic>> get _visible {
    final q = _search.text.trim();
    if (q.isEmpty) return _lists;
    return _lists.where((list) {
      if (containsArabic(xStr(list['ListNameAr']), q)) return true;
      return xList(list['Options']).any(
        (option) => containsArabic(xStr(option['OptionNameAr']), q),
      );
    }).toList();
  }

  Future<void> _run(Future<Map<String, dynamic>> action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await action;
      if (!mounted) return;
      xSnack(context, xStr(result['message'], 'تم الحفظ'));
      await _load();
    } catch (e) {
      if (mounted) xSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final optionsCount = _lists.fold<int>(
      0,
      (sum, list) => sum + xList(list['Options']).length,
    );
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.productVariables),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: xAppBar(
        context,
        title: 'متغيرات المنتج',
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
              icon: Icons.tune_rounded,
              title: 'قوائم المواصفات وخياراتها',
              subtitle: _loading
                  ? 'جارٍ تحميل القوائم…'
                  : '${_lists.length} قائمة — $optionsCount خيار',
            ),
            const SizedBox(height: 12),
            AppSearchField(
              controller: _search,
              hint: 'ابحث باسم القائمة أو الخيار',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل القوائم…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (_visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: AppEmpty(
                  message: 'لا توجد قوائم مطابقة',
                  hint: 'أضف قائمة جديدة من الزر بالأسفل',
                  icon: Icons.tune_rounded,
                  onRefresh: _load,
                ),
              )
            else
              for (final list in _visible) ...[
                _listCard(list, isDark),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.navy,
        icon: const Icon(Icons.playlist_add_rounded),
        label: Text(
          'قائمة جديدة',
          style: xStyle(size: 13.5, weight: FontWeight.w800),
        ),
        onPressed: _busy ? null : () => _listSheet(),
      ),
    );
  }

  Widget _listCard(Map<String, dynamic> list, bool isDark) {
    final listId = xInt(list['ListId']);
    final options = xList(list['Options']);
    final expanded =
        _expanded.contains(listId) || _search.text.trim().isNotEmpty;
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() {
              if (_expanded.contains(listId)) {
                _expanded.remove(listId);
              } else {
                _expanded.add(listId);
              }
            }),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        xStr(list['ListNameAr'], 'قائمة'),
                        style: xStyle(
                          size: 15,
                          weight: FontWeight.w800,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                      Text(
                        '${options.length} خيار'
                        '${xStr(list['ListCode']).isEmpty ? '' : ' — ${xStr(list['ListCode'])}'}',
                        style: xStyle(
                          size: 11.5,
                          color: AppColors.classicText2(isDark),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: AppColors.classicGold(isDark),
                ),
              ],
            ),
          ),
          if (expanded) ...[
            const SizedBox(height: 12),
            if (options.isEmpty)
              Text(
                'لا توجد خيارات في هذه القائمة بعد.',
                style: xStyle(
                  size: 12.5,
                  color: AppColors.classicText2(isDark),
                ),
              )
            else
              for (final option in options) ...[
                _optionRow(list, option, isDark),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: XActionButton(
                    label: 'إضافة خيار',
                    icon: Icons.add_rounded,
                    color: AppColors.classicSuccess(isDark),
                    busy: _busy,
                    onTap: () => _optionSheet(list),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: XActionButton(
                    label: 'تسمية القائمة',
                    icon: Icons.edit_rounded,
                    color: AppColors.classicGold(isDark),
                    busy: _busy,
                    onTap: () => _listSheet(existing: list),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: XActionButton(
                    label: 'حذف القائمة',
                    icon: Icons.delete_outline_rounded,
                    color: AppColors.classicError(isDark),
                    busy: _busy,
                    onTap: () => _deleteList(list),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _optionRow(
    Map<String, dynamic> list,
    Map<String, dynamic> option,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              xStr(option['OptionNameAr'], 'خيار'),
              style: xStyle(
                size: 13.5,
                weight: FontWeight.w700,
                color: AppColors.classicText(isDark),
              ),
            ),
          ),
          IconButton(
            tooltip: 'تسمية الخيار',
            icon: Icon(
              Icons.edit_rounded,
              size: 19,
              color: AppColors.classicGold(isDark),
            ),
            onPressed:
                _busy ? null : () => _optionSheet(list, existing: option),
          ),
          IconButton(
            tooltip: 'حذف الخيار',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 19,
              color: AppColors.classicError(isDark),
            ),
            onPressed: _busy ? null : () => _deleteOption(option),
          ),
        ],
      ),
    );
  }

  Future<void> _listSheet({Map<String, dynamic>? existing}) async {
    final name = TextEditingController(
      text: xStr(existing?['ListNameAr']),
    );
    var saving = false;
    await xSheet<void>(
      context,
      title: existing == null ? 'قائمة مواصفات جديدة' : 'تسمية القائمة',
      body: (setSheet) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            XTextField(
              label: 'اسم القائمة',
              controller: name,
              requiredMark: true,
              hint: 'مثال: نوع القماش',
            ),
            const SizedBox(height: 8),
            Text(
              existing == null
                  ? 'ستُنشأ القائمة مع سؤال مواصفة قياسي مرافق كما في الويب.'
                  : 'ستتحدث أسئلة المواصفة المرافقة بالاسم الجديد كما في الويب.',
              style: xStyle(
                size: 12,
                color: AppColors.classicText2(_isDark),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 14),
            GoldButton(
              label: existing == null ? 'إضافة القائمة' : 'حفظ الاسم',
              icon: Icons.save_rounded,
              onPressed: saving
                  ? null
                  : () async {
                      if (name.text.trim().isEmpty) {
                        xSnack(context, 'اسم القائمة مطلوب', error: true);
                        return;
                      }
                      setSheet(() => saving = true);
                      final action = existing == null
                          ? _service.addProductVariableList(
                              name.text.trim(),
                            )
                          : _service.renameProductVariableList(
                              xInt(existing['ListId']),
                              name.text.trim(),
                            );
                      if (context.mounted) Navigator.pop(context);
                      await _run(action);
                    },
            ),
          ],
        );
      },
    );
  }

  Future<void> _optionSheet(
    Map<String, dynamic> list, {
    Map<String, dynamic>? existing,
  }) async {
    final name = TextEditingController(
      text: xStr(existing?['OptionNameAr']),
    );
    var saving = false;
    await xSheet<void>(
      context,
      title: existing == null
          ? 'خيار جديد — ${xStr(list['ListNameAr'])}'
          : 'تسمية الخيار',
      body: (setSheet) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            XTextField(
              label: 'اسم الخيار',
              controller: name,
              requiredMark: true,
            ),
            const SizedBox(height: 8),
            Text(
              'خيار «لا يوجد» غير مسموح؛ هو إجابة على المنتج وليس '
              'اختيارًا في القائمة.',
              style: xStyle(
                size: 12,
                color: AppColors.classicText2(_isDark),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 14),
            GoldButton(
              label: existing == null ? 'إضافة الخيار' : 'حفظ الاسم',
              icon: Icons.save_rounded,
              onPressed: saving
                  ? null
                  : () async {
                      if (name.text.trim().isEmpty) {
                        xSnack(context, 'اسم الخيار مطلوب', error: true);
                        return;
                      }
                      setSheet(() => saving = true);
                      final action = existing == null
                          ? _service.addProductVariableOption(
                              xInt(list['ListId']),
                              name.text.trim(),
                            )
                          : _service.renameProductVariableOption(
                              xInt(existing['OptionId']),
                              name.text.trim(),
                            );
                      if (context.mounted) Navigator.pop(context);
                      await _run(action);
                    },
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteList(Map<String, dynamic> list) async {
    final confirmed = await xConfirm(
      context,
      title: 'حذف قائمة المواصفات',
      message:
          'سيُحذف «${xStr(list['ListNameAr'])}» وخياراته إن لم توجد '
          'إجابات حقيقية عليه في المنتجات. إن وُجدت إجابات سيرفض '
          'الخادم الحذف كما في الويب.',
      confirmLabel: 'حذف القائمة',
      danger: true,
    );
    if (!confirmed) return;
    await _run(
      _service.removeProductVariableList(xInt(list['ListId'])),
    );
  }

  Future<void> _deleteOption(Map<String, dynamic> option) async {
    final confirmed = await xConfirm(
      context,
      title: 'حذف خيار المواصفة',
      message:
          'سيُحذف «${xStr(option['OptionNameAr'])}». إن كان مستخدمًا '
          'في منتجات سيُعطَّل ويُحفظ نصه على المنتجات كما في الويب.',
      confirmLabel: 'حذف الخيار',
      danger: true,
    );
    if (!confirmed) return;
    await _run(
      _service.removeProductVariableOption(xInt(option['OptionId'])),
    );
  }
}
