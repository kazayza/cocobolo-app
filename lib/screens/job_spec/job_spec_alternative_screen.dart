import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_spec_service.dart';
import '../../services/product_extras_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/spec_variables_editor.dart';
import '../manufacturing/manufacturing_common.dart';
import 'job_spec_common.dart';

/// اقتراح بديل من المصنع: الاسم والمواصفات ومتغيرات البديل وشيت
/// التكلفة ثلاثي الباقات ومدة التصنيع وملاحظة التصنيع والصور —
/// كما في بلازور. التكلفة وحدها، والبيع يُحسب في الخادم.
class JobSpecAlternativeScreen extends StatefulWidget {
  final int productId;
  final String productName;

  /// لقطة ثابتة للاختبارات البصرية فقط (بلا شبكة).
  final Map<String, dynamic>? debugSnapshot;

  const JobSpecAlternativeScreen({
    super.key,
    required this.productId,
    required this.productName,
    this.debugSnapshot,
  });

  @override
  State<JobSpecAlternativeScreen> createState() =>
      _JobSpecAlternativeScreenState();
}

class _JobSpecAlternativeScreenState extends State<JobSpecAlternativeScreen> {
  final JobSpecService _service = JobSpecService();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _spec = TextEditingController();
  final TextEditingController _manufacturing = TextEditingController();
  final TextEditingController _period = TextEditingController();
  final JsCostSheet _sheet = JsCostSheet();
  final Map<int, SpecAnswerDraft> _drafts = {};
  final List<String> _imagePaths = [];
  List<SpecQuestion> _questions = [];
  List<String> _itemNames = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.debugSnapshot != null) {
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _spec.dispose();
    _manufacturing.dispose();
    _period.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ProductExtrasService().fetchSpecQuestions(),
        _service.getPricing(widget.productId),
      ]);
      if (!mounted) return;
      setState(() {
        _questions = results[0] as List<SpecQuestion>;
        final pricing = results[1] as Map<String, dynamic>;
        _itemNames =
            (pricing['itemNames'] is List ? (pricing['itemNames'] as List) : const []).map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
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
        _error = 'تعذر تجهيز اقتراح البديل، تحقق من الاتصال ثم حاول مرة أخرى.';
        _loading = false;
      });
    }
  }

  Future<void> _pickImages() async {
    if (_imagePaths.length >= 6) {
      jsSnack(context, 'الحد الأقصى 6 صور للبديل.', error: true);
      return;
    }
    final picked = await ImagePicker().pickMultiImage(imageQuality: 85);
    if (!mounted || picked.isEmpty) return;
    setState(() {
      for (final file in picked) {
        if (_imagePaths.length < 6) _imagePaths.add(file.path);
      }
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      jsSnack(context, 'أدخل اسم البديل.', error: true);
      return;
    }
    final period = int.tryParse(_period.text.trim()) ?? 0;
    if (period <= 0) {
      jsSnack(context, 'أدخل مدة تصنيع البديل بالأيام.', error: true);
      return;
    }
    if (!jsTiers.any(_sheet.hasAmounts)) {
      jsSnack(context, 'أدخل تكلفة البديل في باقة واحدة على الأقل.',
          error: true);
      return;
    }
    final statementError = _sheet.statementError();
    if (statementError != null) {
      jsSnack(context, statementError, error: true);
      return;
    }
    final missing = SpecRules.missingNames(_questions, _drafts);
    if (missing.isNotEmpty) {
      jsSnack(
        context,
        'أكمل متغيرات البديل: ${missing.join('، ')}',
        error: true,
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await _service.proposeAlternative(
        widget.productId,
        alternativeName: name,
        specificationSummary: _spec.text,
        manufacturingDescription: _manufacturing.text,
        period: period,
        sheets: _sheet.toApi(),
        specAnswers: [
          for (final draft in _drafts.values)
            if (draft.hasValue) draft.toJson(),
        ],
        imagePaths: _imagePaths,
      );
      if (!mounted) return;
      jsSnack(context, mStr(result['message'], 'تم إرسال البديل المقترح'));
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) jsSnack(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        jsSnack(context, 'تعذر إرسال البديل، حاول مرة أخرى.', error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(context, title: 'اقتراح بديل'),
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
                      icon: Icons.swap_horiz_rounded,
                      title: widget.productName,
                      subtitle: 'بديل من المصنع بمواصفاته وتكلفته',
                    ),
                    const SizedBox(height: 14),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MTextField(
                            controller: _name,
                            label: 'اسم البديل',
                            requiredMark: true,
                          ),
                          const SizedBox(height: 12),
                          MTextField(
                            controller: _spec,
                            label: 'مواصفات البديل',
                            maxLines: 4,
                          ),
                          const SizedBox(height: 12),
                          MTextField(
                            controller: _manufacturing,
                            label: 'ملاحظة التصنيع',
                            maxLines: 3,
                          ),
                          const SizedBox(height: 12),
                          MTextField(
                            controller: _period,
                            label: 'مدة التصنيع (يوم)',
                            requiredMark: true,
                            keyboardType: TextInputType.number,
                          ),
                        ],
                      ),
                    ),
                    if (_questions.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      AppCard(
                        child: SpecVariablesEditor(
                          title: 'متغيرات البديل',
                          questions: _questions,
                          drafts: _drafts,
                          onChanged: () => setState(() {}),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'تكلفة البديل: ستاندرد / بريميوم / إيليت',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 14),
                          JsCostSheetEditor(
                            sheet: _sheet,
                            itemNames: _itemNames,
                            onChanged: () => setState(() {}),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'صور البديل (${_imagePaths.length}/6)',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              MChip(
                                label: 'إضافة صور',
                                active: false,
                                icon: Icons.add_photo_alternate_rounded,
                                onTap: _pickImages,
                              ),
                            ],
                          ),
                          if (_imagePaths.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final path in _imagePaths)
                                  Stack(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.md),
                                        child: Image.file(
                                          File(path),
                                          width: 84,
                                          height: 84,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                      PositionedDirectional(
                                        top: 2,
                                        end: 2,
                                        child: InkWell(
                                          onTap: () => setState(
                                              () => _imagePaths.remove(path)),
                                          child: Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: BoxDecoration(
                                              color: AppColors.navy
                                                  .withValues(alpha: 0.85),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.close_rounded,
                                              size: 15,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    MActionButton(
                      label: 'إرسال البديل المقترح',
                      icon: Icons.send_rounded,
                      color: AppColors.gold,
                      busy: _busy,
                      onTap: _save,
                    ),
                  ],
                ),
    );
  }
}
