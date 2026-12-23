import 'package:flutter/material.dart';
import 'app_snackbar.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../services/permission_service.dart';
import '../services/product_extras_service.dart';
import '../services/theme_service.dart';
import 'design_kit.dart';
import 'spec_variables_editor.dart';

/// قسم بدائل المصنع — مرآة قسم البدائل في نموذج منتج بلازور:
/// بدائل بمواصفات وصور ومدة وتكلفة، واعتماد واحد فقط يصير المرجع
/// الرسمي للتنفيذ وأمر التشغيل. الإدارة للمصنع والمحاسب والأدمن،
/// والاعتماد/الرفض لمدير الحسابات ومدير المبيعات والأدمن، والعرض
/// لأدوار رؤية التكلفة. أسعار البيع المقترحة تُحسب خادميًا من
/// التكلفة ونسب الربح — لا تُدخَل يدويًا كما في بلازور.
class FactoryAlternativesSection extends StatefulWidget {
  final int productId;

  /// يُستدعى بعد اعتماد بديل لأن أسعار المنتج وحالته تتغير
  final VoidCallback? onProductChanged;

  /// وضع القراءة فقط (تبويب الأسعار في التفاصيل): بلا إضافة/تعديل/حذف،
  /// مع بقاء الاعتماد/الرفض لمن يملكه
  final bool readOnly;

  const FactoryAlternativesSection({
    super.key,
    required this.productId,
    this.onProductChanged,
    this.readOnly = false,
  });

  @override
  State<FactoryAlternativesSection> createState() =>
      _FactoryAlternativesSectionState();
}

class _FactoryAlternativesSectionState
    extends State<FactoryAlternativesSection> {
  final _service = ProductExtrasService();
  List<FactoryAlternative> _items = [];
  bool _loading = true;
  bool _busy = false;

  // متغيرات المواصفات (Spec) — أسئلة قياسية واحدة لقسم البدائل
  // كله، ومسودات كل بديل تُجلب عند فتح محرره
  List<SpecQuestion> _specQuestions = [];

  bool get _isDark => ThemeService().isDarkMode;
  Color get _text => AppColors.text(_isDark);
  Color get _text2 => AppColors.textSecondary(_isDark);
  Color get _goldText => _isDark ? AppColors.gold : AppColors.goldDark;
  PermissionService get _perm => PermissionService();
  bool get _canManage =>
      !widget.readOnly && _perm.canManageFactoryAlternatives;
  bool get _canApprove => _perm.canApproveFactoryAlternatives;

  String _money(double? v) => v == null
      ? '—'
      : NumberFormat('#,##0.##', 'en_US').format(v);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await _service.fetchAlternatives(widget.productId);
    final questions = await _service.fetchSpecQuestions();
    if (!mounted) return;
    setState(() {
      _items = items;
      _specQuestions = questions;
      _loading = false;
    });
  }

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    AppSnackbar.show(context, message, type: AppSnackbar.typeFor(error ? AppColors.error : AppColors.success), backgroundColor: error ? AppColors.error : AppColors.success);
  }

  Future<bool> _confirm(String title, String body) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(_isDark),
        title: Text(title, style: TextStyle(color: _text, fontSize: 16)),
        content: Text(body, style: TextStyle(color: _text2, fontSize: 13.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('إلغاء', style: TextStyle(color: _text2)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('تأكيد',
                style: TextStyle(
                    color: _goldText, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _approve(FactoryAlternative alt) async {
    final ok = await _confirm(
      'اعتماد البديل',
      'اعتماد «${alt.alternativeName}» يجعله المرجع الرسمي للمنتج: '
      'تُنسخ تكاليفه وأسعار بيعه ومدته إلى المنتج، ويُلغى اعتماد أي بديل آخر.',
    );
    if (!ok) return;
    setState(() => _busy = true);
    final result =
        await _service.approveAlternative(widget.productId, alt.alternativeId);
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(result.message, error: !result.success);
    if (result.success) {
      await _load();
      widget.onProductChanged?.call();
    }
  }

  Future<void> _reject(FactoryAlternative alt) async {
    final ok = await _confirm(
        'رفض البديل', 'سيُعلَّم البديل «${alt.alternativeName}» مرفوضًا.');
    if (!ok) return;
    setState(() => _busy = true);
    final result =
        await _service.rejectAlternative(widget.productId, alt.alternativeId);
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(result.message, error: !result.success);
    if (result.success) await _load();
  }

  Future<void> _delete(FactoryAlternative alt) async {
    final ok = await _confirm(
        'حذف البديل', 'سيُحذف البديل «${alt.alternativeName}» نهائيًا.');
    if (!ok) return;
    setState(() => _busy = true);
    final result =
        await _service.deleteAlternative(widget.productId, alt.alternativeId);
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(result.message, error: !result.success);
    if (result.success) await _load();
  }

  Future<void> _addImage(FactoryAlternative alt) async {
    final picker = ImagePicker();
    final picked =
        await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;
    setState(() => _busy = true);
    final result = await _service.uploadAlternativeImage(
        widget.productId, alt.alternativeId, picked.path);
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(result.message, error: !result.success);
    if (result.success) await _load();
  }

  Future<void> _deleteImage(
      FactoryAlternative alt, FactoryAlternativeImage img) async {
    final result = await _service.deleteAlternativeImage(
        widget.productId, alt.alternativeId, img.alternativeImageId);
    _toast(result.message, error: !result.success);
    if (result.success) await _load();
  }

  Color _statusColor(FactoryAlternative alt) {
    if (alt.isApproved) {
      return _isDark ? AppColors.successLight : AppColors.success;
    }
    if (alt.isRejected) {
      return _isDark ? AppColors.errorLight : AppColors.error;
    }
    return _isDark ? AppColors.warningLight : AppColors.warning;
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.lg,
      color: AppColors.surface(_isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.factory_outlined, size: 19, color: _goldText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'بدائل المصنع',
                  style: TextStyle(
                      color: _text, fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
              ),
              if (_items.isNotEmpty)
                StatusBadge(
                  label: '${_items.length} بديل',
                  color: _isDark ? AppColors.infoLight : AppColors.info,
                  small: true,
                ),
              if (_canManage) ...[
                const SizedBox(width: 8),
                IconButton(
                  onPressed: _busy ? null : () => _openEditor(null),
                  icon: Icon(Icons.add_circle_outline,
                      color: _goldText, size: 24),
                  tooltip: 'إضافة بديل',
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'بدائل يقترحها المصنع بمواصفات ومدة وتكلفة مختلفة — اعتماد واحد فقط يصير المرجع الرسمي.',
            style: TextStyle(color: _text2, fontSize: 11.5),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'لا توجد بدائل مقترحة بعد',
                style: TextStyle(color: _text2, fontSize: 12.5),
              ),
            )
          else
            ..._items.map(_buildAlternativeCard),
        ],
      ),
    );
  }

  Widget _buildAlternativeCard(FactoryAlternative alt) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card(_isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: alt.isPrimary
              ? AppColors.gold.withValues(alpha: 0.55)
              : AppColors.cardBorder(_isDark),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  alt.alternativeName,
                  style: TextStyle(
                      color: _text, fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
              ),
              StatusBadge(
                  label: alt.statusLabel, color: _statusColor(alt), small: true),
              if (alt.isPrimary) ...[
                const SizedBox(width: 6),
                StatusBadge(
                  label: 'المرجع الرسمي',
                  color: _goldText,
                  icon: Icons.verified_rounded,
                  small: true,
                ),
              ],
            ],
          ),
          if (alt.specificationSummary != null &&
              alt.specificationSummary!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(alt.specificationSummary!,
                style: TextStyle(color: _text2, fontSize: 12)),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _miniFact('المدة', alt.period == null ? '—' : '${alt.period} يوم'),
              _miniFact('تكلفة ستاندرد', _money(alt.purchasePriceCClass)),
              _miniFact('تكلفة بريميوم', _money(alt.purchasePricePremium)),
              _miniFact('تكلفة إيليت', _money(alt.purchasePriceElite)),
              // البيع المقترح لقائمة السماح الستة فقط — المصنع
              // يرى البديل وتكلفته ولا يرى بيعه (والخادم يحذفه)
              if (_perm.canViewProductSalePrice)
                _miniFact('بيع بريميوم (مقترح)',
                    _money(alt.suggestedSalePricePremium)),
            ],
          ),
          if (alt.images.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: alt.images.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final img = alt.images[i];
                  return Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          img.fullUrl,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 64,
                            height: 64,
                            color: AppColors.inputFill(_isDark),
                            child: Icon(Icons.broken_image_outlined,
                                color: _text2, size: 20),
                          ),
                        ),
                      ),
                      if (img.isPrimary)
                        Positioned(
                          bottom: 3,
                          right: 3,
                          child: Icon(Icons.star_rounded,
                              size: 15, color: AppColors.gold),
                        ),
                      if (_canManage && !alt.isApproved)
                        Positioned(
                          top: 2,
                          left: 2,
                          child: GestureDetector(
                            onTap: () => _deleteImage(alt, img),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: AppColors.error,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close,
                                  color: Colors.white, size: 11),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (_canManage && !alt.isApproved)
                _actionChip(Icons.edit_outlined, 'تعديل',
                    () => _openEditor(alt)),
              if (_canManage && !alt.isApproved)
                _actionChip(Icons.add_photo_alternate_outlined, 'صورة',
                    () => _addImage(alt)),
              if (_canApprove && !alt.isApproved)
                _actionChip(Icons.check_circle_outline, 'اعتماد',
                    () => _approve(alt),
                    color: _isDark
                        ? AppColors.successLight
                        : AppColors.success),
              if (_canApprove && !alt.isApproved)
                _actionChip(Icons.cancel_outlined, 'رفض', () => _reject(alt),
                    color:
                        _isDark ? AppColors.errorLight : AppColors.error),
              if (_canManage && !alt.isApproved && !alt.isPrimary)
                _actionChip(Icons.delete_outline, 'حذف', () => _delete(alt),
                    color:
                        _isDark ? AppColors.errorLight : AppColors.error),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniFact(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: TextStyle(color: _text2, fontSize: 10.5)),
        Text(value,
            style: TextStyle(
                color: _text, fontSize: 12.5, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _actionChip(IconData icon, String label, VoidCallback onTap,
      {Color? color}) {
    final c = color ?? _goldText;
    return InkWell(
      onTap: _busy ? null : onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: c),
            const SizedBox(width: 5),
            Text(label,
                style:
                    TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  // ═══════════════ محرر البديل ═══════════════

  Future<void> _openEditor(FactoryAlternative? existing) async {
    final nameCtrl =
        TextEditingController(text: existing?.alternativeName ?? '');
    final specCtrl =
        TextEditingController(text: existing?.specificationSummary ?? '');
    final mfgCtrl =
        TextEditingController(text: existing?.manufacturingDescription ?? '');
    final periodCtrl = TextEditingController(
        text: existing?.period?.toString() ?? '');
    final costCCtrl = TextEditingController(
        text: existing?.purchasePriceCClass?.toString() ?? '');
    final costPCtrl = TextEditingController(
        text: existing?.purchasePricePremium?.toString() ?? '');
    final costECtrl = TextEditingController(
        text: existing?.purchasePriceElite?.toString() ?? '');
    String? errorText;

    // متغيرات البديل (Spec) — مرآة _altSpecDrafts في بلازور:
    // تُجلب للبديل القائم عند فتح محرره، وتُحفظ بعد حفظ البديل
    final specDrafts = <int, SpecAnswerDraft>{};
    var specSavedImages = <SpecVariableImage>[];
    final specStagedImages = <int, List<String>>{};
    if (existing != null) {
      specDrafts.addAll(await _service.fetchSpecAnswers(
          'Alternative', existing.alternativeId));
      specSavedImages = await _service.fetchSpecVariableImages(
          'Alternative', existing.alternativeId);
    }

    Future<void> pickSpecImages(
        int questionId, StateSetter setSheetState) async {
      final picked =
          await ImagePicker().pickMultiImage(imageQuality: 85);
      if (picked.isEmpty) return;
      if (existing != null) {
        for (final file in picked) {
          final result = await _service.uploadSpecVariableImage(
              'Alternative', existing.alternativeId, questionId, file.path);
          if (!result.success) {
            setSheetState(() => errorText = result.message);
            return;
          }
        }
        final images = await _service.fetchSpecVariableImages(
            'Alternative', existing.alternativeId);
        setSheetState(() => specSavedImages = images);
      } else {
        setSheetState(() {
          specStagedImages
              .putIfAbsent(questionId, () => <String>[])
              .addAll(picked.map((f) => f.path));
        });
      }
    }

    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface(_isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            Widget field(String label, TextEditingController ctrl,
                {int lines = 1, bool number = false, bool required = false}) {
            return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: ctrl,
                  maxLines: lines,
                  keyboardType:
                      number ? TextInputType.number : TextInputType.text,
                  style: TextStyle(color: _text, fontSize: 13.5),
                  decoration: InputDecoration(
                    labelText: required ? '$label *' : label,
                    labelStyle: TextStyle(color: _text2, fontSize: 12.5),
                    filled: true,
                    fillColor: AppColors.inputFill(_isDark),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                  ),
                ),
              );
            }

              // حفظ البديل ومتغيراته — يُستدعى من زر «حفظ البديل»
            // ومن «حفظ المتغيرات» في خطوة مقاسات المحرر
            Future<void> saveAlternative() async {
                              // حارس اكتمال متغيرات البديل — مرآة
                              // SaveAlternativeAsync في بلازور: لا حفظ
                              // قبل إكمال كل متغير كتالوج، و«لا يوجد»
                              // إجابة مقبولة
                              final missingAlt = SpecRules.missingNames(
                                  _specQuestions, specDrafts);
                              if (missingAlt.isNotEmpty) {
                                setSheetState(() => errorText =
                                    SpecRules.missingMessage(
                                        'متغيرات البديل', missingAlt));
                                return;
                              }
                              final data = <String, dynamic>{
                                'alternativeName': nameCtrl.text.trim(),
                                'specificationSummary': specCtrl.text.trim(),
                                'manufacturingDescription':
                                    mfgCtrl.text.trim(),
                                'period': int.tryParse(periodCtrl.text),
                                'purchasePriceCClass':
                                    double.tryParse(costCCtrl.text),
                                'purchasePricePremium':
                                    double.tryParse(costPCtrl.text),
                                'purchasePriceElite':
                                    double.tryParse(costECtrl.text),
                              };
                              int? altId = existing?.alternativeId;
                              if (existing == null) {
                                final created =
                                    await _service.createAlternativeWithId(
                                        widget.productId, data);
                                if (!created.success) {
                                  setSheetState(
                                      () => errorText = created.message);
                                  return;
                                }
                                altId = created.alternativeId;
                              } else {
                                final result =
                                    await _service.updateAlternative(
                                        widget.productId,
                                        existing.alternativeId,
                                        data);
                                if (!result.success) {
                                  setSheetState(
                                      () => errorText = result.message);
                                  return;
                                }
                              }
                              // حفظ المتغيرات بعد البديل (ترتيب بلازور)،
                              // ثم صور المتغيرات المرحّلة للبديل الجديد
                              if (altId != null) {
                                final answers = specDrafts.values
                                    .where((d) => d.hasValue)
                                    .toList();
                                if (_specQuestions.isNotEmpty ||
                                    answers.isNotEmpty) {
                                  final specResult =
                                      await _service.saveSpecAnswers(
                                          'Alternative', altId, answers);
                                  if (!specResult.success) {
                                    setSheetState(() => errorText =
                                        specResult.message.isNotEmpty
                                            ? specResult.message
                                            : 'تم حفظ البديل لكن فشل حفظ متغيراته');
                                    return;
                                  }
                                }
                                for (final entry
                                    in specStagedImages.entries) {
                                  for (final path in entry.value) {
                                    final up = await _service
                                        .uploadSpecVariableImage(
                                            'Alternative',
                                            altId,
                                            entry.key,
                                            path);
                                    if (!up.success) {
                                      setSheetState(() => errorText =
                                          'تم حفظ البديل لكن فشل رفع إحدى صور المتغيرات');
                                      return;
                                    }
                                  }
                                }
                              }
                              if (ctx.mounted) Navigator.pop(ctx, true);
                            }

            return Padding(
              padding: EdgeInsets.only(
                left: 18,
                right: 18,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 18,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      existing == null ? 'إضافة بديل مصنع' : 'تعديل بديل مصنع',
                      style: TextStyle(
                          color: _text,
                          fontSize: 16,
                          fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'سعر البيع المقترح يُحسب تلقائيًا من التكلفة ونسبة الربح المعتمدة.',
                      style: TextStyle(color: _text2, fontSize: 11.5),
                    ),
                    const SizedBox(height: 14),
                    field('اسم البديل', nameCtrl, required: true),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: field('مدة التصنيع (يوم)', periodCtrl,
                                number: true, required: true)),
                      ],
                    ),
                    field('المواصفات', specCtrl, lines: 2),
                    field('وصف التصنيع', mfgCtrl, lines: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: field('تكلفة ستاندرد', costCCtrl,
                                number: true)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: field('تكلفة بريميوم', costPCtrl,
                                number: true)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: field('تكلفة إيليت', costECtrl,
                                number: true)),
                      ],
                    ),
                    if (_specQuestions.isNotEmpty) ...[
                      SpecVariablesEditor(
                        title: 'متغيرات البديل',
                        questions: _specQuestions,
                        drafts: specDrafts,
                        savedImages: specSavedImages,
                        stagedImages: specStagedImages,
                        onChanged: () => setSheetState(() {}),
                        onFinish: saveAlternative,
                        onPickImages: (qid) =>
                            pickSpecImages(qid, setSheetState),
                        onRemoveSavedImage: (img) async {
                          if (existing == null) return;
                          final result =
                              await _service.deleteSpecVariableImage(
                                  'Alternative',
                                  existing.alternativeId,
                                  img.imageId);
                          if (result.success) {
                            setSheetState(() => specSavedImages =
                                specSavedImages
                                    .where((i) => i.imageId != img.imageId)
                                    .toList());
                          } else {
                            setSheetState(
                                () => errorText = result.message);
                          }
                        },
                        onRemoveStagedImage: (qid, path) =>
                            setSheetState(() {
                          specStagedImages[qid]?.remove(path);
                        }),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (errorText != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(errorText!,
                            style: const TextStyle(
                                color: AppColors.error, fontSize: 12.5)),
                      ),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: GoldButton(
                            label: 'حفظ البديل',
                            icon: Icons.save_rounded,
                            onPressed: saveAlternative,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('إلغاء'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (saved == true) {
      _toast(existing == null ? 'تمت إضافة البديل' : 'تم حفظ البديل');
      await _load();
    }
  }
}
