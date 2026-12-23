import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_spec_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'job_spec_common.dart';

/// تسعير المصنع ثلاثي الباقات (ستاندرد/بريميوم/إيليت):
/// «المنتج بالكامل» مدمج للقراءة فقط، و«بالمكونات» لتحرير شيت
/// المنتج وكل مكوّن — كما في بلازور. التكلفة وحدها هنا، ولا
/// سعر بيع لأي دور؛ البيع يُحسب في الخادم من نسب الربح المفعّلة
/// مقربًا لأعلى لأقرب 100. التسعير Admin/AccountManager/factory،
/// والمحاسب يعرض التكلفة فقط.
class JobSpecPricingScreen extends StatefulWidget {
  final int productId;
  final String productName;

  /// لقطة ثابتة للاختبارات البصرية فقط (بلا شبكة).
  final Map<String, dynamic>? debugSnapshot;

  const JobSpecPricingScreen({
    super.key,
    required this.productId,
    required this.productName,
    this.debugSnapshot,
  });

  @override
  State<JobSpecPricingScreen> createState() => _JobSpecPricingScreenState();
}

class _JobSpecPricingScreenState extends State<JobSpecPricingScreen> {
  final JobSpecService _service = JobSpecService();
  final TextEditingController _period = TextEditingController();
  final TextEditingController _manufacturing = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _data = const {};
  JsCostSheet _sheet = JsCostSheet();
  JsCostSheet _merged = JsCostSheet();
  final Map<int, JsCostSheet> _parts = {};
  final Set<int> _expandedParts = {};
  String _mode = 'whole';

  bool get _canPrice => mBool(_data['canPrice']);
  List<String> get _itemNames =>
      (_data['itemNames'] is List ? (_data['itemNames'] as List) : const []).map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
  List<Map<String, dynamic>> get _components => mList(_data['components']);

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _apply(snapshot);
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _period.dispose();
    _manufacturing.dispose();
    super.dispose();
  }

  void _apply(Map<String, dynamic> data) {
    _data = data;
    _sheet = JsCostSheet.fromApi(data['sheets']);
    _merged = JsCostSheet.fromApi(data['merged']);
    _parts.clear();
    final partSheets = mMap(data['parts']);
    for (final component in _components) {
      final id = mInt(component['componentId']);
      _parts[id] = JsCostSheet.fromApi(partSheets['$id']);
    }
    final period = mInt(data['period']);
    _period.text = period > 0 ? '$period' : '';
    _manufacturing.text = mStr(data['manufacturing']);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getPricing(widget.productId);
      if (!mounted) return;
      setState(() {
        _apply(data);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر جلب شيت التسعير، تحقق من الاتصال ثم حاول مرة أخرى.';
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    final period = int.tryParse(_period.text.trim()) ?? 0;
    if (period <= 0) {
      jsSnack(context, 'أدخل مدة التصنيع بالأيام.', error: true);
      return;
    }
    final statementError = _sheet.statementError() ??
        _parts.values
            .map((part) => part.statementError())
            .firstWhere((e) => e != null, orElse: () => null);
    if (statementError != null) {
      jsSnack(context, statementError, error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await _service.savePricing(
        widget.productId,
        sheets: _sheet.toApi(),
        parts: {
          for (final entry in _parts.entries)
            '${entry.key}': entry.value.toApi(),
        },
        period: period,
        manufacturing: _manufacturing.text,
      );
      if (!mounted) return;
      final warning = mStr(result['warning']);
      jsSnack(
        context,
        warning.isEmpty
            ? mStr(result['message'], 'تم حفظ التسعير')
            : '${mStr(result['message'], 'تم حفظ التسعير')} $warning',
      );
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) jsSnack(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        jsSnack(context, 'تعذر حفظ التسعير، حاول مرة أخرى.', error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _keepCost() async {
    final saved = mMap(_data['costs']);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('التكلفة كما هي'),
        content: Text(
          'اعتماد التكلفة المحفوظة كما هي دون تغيير؟\n'
          'ستاندرد: ${jsMoney(saved['CClass'])}\n'
          'بريميوم: ${jsMoney(saved['Premium'])}\n'
          'إيليت: ${jsMoney(saved['Elite'])}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('التكلفة كما هي'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _service.keepCost(widget.productId);
      if (!mounted) return;
      jsSnack(context, mStr(result['message'], 'تم اعتماد التكلفة كما هي'));
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) jsSnack(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        jsSnack(context, 'تعذر اعتماد التكلفة، حاول مرة أخرى.', error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _savedCostsCard(bool isDark) {
    final saved = mMap(_data['costs']);
    final hasSaved = jsTiers.any((t) => mNum(saved[t]) > 0);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.savings_rounded,
                color: AppColors.classicGold(isDark),
                size: 19,
              ),
              const SizedBox(width: 8),
              Text(
                'التكلفة المحفوظة',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!hasSaved)
            Text(
              'لا توجد تكلفة محفوظة لهذا المنتج بعد.',
              style: TextStyle(color: AppColors.classicText2(isDark)),
            )
          else
            Row(
              children: [
                for (final tier in jsTiers) ...[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          jsTierLabels[tier]!,
                          style: TextStyle(
                            color: AppColors.classicGold(isDark),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          jsMoney(saved[tier]),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          if (_canPrice && mBool(_data['canKeepCost'])) ...[
            const SizedBox(height: 14),
            MActionButton(
              label: 'التكلفة كما هي',
              icon: Icons.verified_rounded,
              color: AppColors.classicSuccess(isDark),
              busy: _busy,
              onTap: _keepCost,
            ),
          ],
        ],
      ),
    );
  }

  Widget _componentCard(Map<String, dynamic> component) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final id = mInt(component['componentId']);
    final expanded = _expandedParts.contains(id);
    final part = _parts[id] ?? JsCostSheet();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() {
              if (expanded) {
                _expandedParts.remove(id);
              } else {
                _expandedParts.add(id);
              }
            }),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Row(
              children: [
                jsImage(isDark, component['imageUrl'], size: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mStr(component['name'], 'مكوّن'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'الكمية: ${mQty(component['quantity'])} • '
                        'الإجمالي: ${jsMoney(part.total('CClass'))} / '
                        '${jsMoney(part.total('Premium'))} / '
                        '${jsMoney(part.total('Elite'))}',
                        style: TextStyle(
                          color: AppColors.classicText2(isDark),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: AppColors.classicText2(isDark),
                ),
              ],
            ),
          ),
          if (expanded) ...[
            const SizedBox(height: 12),
            JsCostSheetEditor(
              sheet: part,
              itemNames: _itemNames,
              readOnly: !_canPrice,
              onChanged: () => setState(() {}),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final readOnly = !_canPrice;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(context, title: 'تسعير المصنع'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? AppEmpty(
                  message: _error!,
                  icon: Icons.cloud_off_rounded,
                  refreshLabel: 'إعادة المحاولة',
                  onRefresh: _load,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                  children: [
                    mAnchor(
                      context,
                      icon: Icons.calculate_rounded,
                      title: widget.productName.isEmpty
                          ? mStr(_data['productName'], 'المنتج')
                          : widget.productName,
                      subtitle: readOnly
                          ? 'عرض التكلفة ثلاثية الباقات فقط'
                          : 'شيت التكلفة: ستاندرد / بريميوم / إيليت',
                    ),
                    const SizedBox(height: 14),
                    _savedCostsCard(isDark),
                    if (mBool(_data['hasOpenChangeRequest']) &&
                        !mBool(_data['canKeepCost'])) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.classicWarning(isDark)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(
                            color: AppColors.classicWarning(isDark)
                                .withValues(alpha: 0.5),
                          ),
                        ),
                        child: const Text(
                          'يوجد طلب تعديل مفتوح، ولا توجد تكلفة محفوظة '
                          'لاعتمادها كما هي؛ أدخل شيت التكلفة ثم احفظ.',
                          style: TextStyle(height: 1.55),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    MSegmented(
                      options: const [
                        ('whole', 'المنتج بالكامل', Icons.merge_rounded),
                        ('parts', 'بالمكونات', Icons.widgets_rounded),
                      ],
                      value: _mode,
                      onChanged: (value) => setState(() => _mode = value),
                    ),
                    const SizedBox(height: 14),
                    if (_mode == 'whole')
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'المنتج بالكامل (مدمج للقراءة فقط)',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'شيت المنتج ومكوناته مضروبة في كمياتها، '
                              'والنسب محسوبة مرة واحدة على المدمج.',
                              style: TextStyle(
                                color: AppColors.classicText2(isDark),
                                fontSize: 12.5,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 14),
                            JsCostSheetEditor(
                              sheet: _merged,
                              readOnly: true,
                            ),
                          ],
                        ),
                      )
                    else ...[
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'شيت المنتج نفسه',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 14),
                            JsCostSheetEditor(
                              sheet: _sheet,
                              itemNames: _itemNames,
                              readOnly: readOnly,
                              onChanged: () => setState(() {}),
                            ),
                          ],
                        ),
                      ),
                      for (final component in _components) ...[
                        const SizedBox(height: 12),
                        _componentCard(component),
                      ],
                    ],
                    const SizedBox(height: 14),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MTextField(
                            controller: _period,
                            label: 'مدة التصنيع (يوم)',
                            requiredMark: true,
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: 12),
                          MTextField(
                            controller: _manufacturing,
                            label: 'ملاحظة التصنيع',
                            maxLines: 3,
                          ),
                        ],
                      ),
                    ),
                    if (_canPrice) ...[
                      const SizedBox(height: 16),
                      MActionButton(
                        label: 'حفظ التسعير',
                        icon: Icons.save_rounded,
                        color: AppColors.gold,
                        busy: _busy,
                        onTap: _save,
                      ),
                    ],
                  ],
                ),
    );
  }
}
