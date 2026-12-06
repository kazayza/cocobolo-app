import 'dart:io';

import 'package:flutter/material.dart';

import '../services/app_colors.dart';
import '../services/product_extras_service.dart';
import '../services/theme_service.dart';

/// محرر متغيرات المواصفات — بتصميم «التركيز» المعتمد من المالك:
/// خطوات متتابعة (متغير كتالوجي في كل خطوة + خطوة مقاسات ختامية)،
/// شريط تقدم مقسّم، ميدالية مرقّمة، لوحة «القيمة المختارة»، رقائق
/// خيارات كبيرة، وصور لكل متغير في خطوته، وشريط تنقّل كحلي ثابت
/// أسفل المحرر (السابق/التالي، وفي خطوة المقاسات «حفظ المتغيرات»).
/// المنطق والبيانات والحارس كما في مرآة بلازور (SpecValueRows +
/// SpecFieldsEditor): المسودات قاموس مشترك مع الأب تُحرَّر في
/// مكانها، و«لا يوجد» إجابة مقبولة، والحفظ يُمنع حتى اكتمال كل
/// متغير — والصور المحفوظة والمرحّلة يديرها الأب عبر النداءات.
class SpecVariablesEditor extends StatefulWidget {
  final String title;
  final List<SpecQuestion> questions;
  final Map<int, SpecAnswerDraft> drafts;
  final List<SpecVariableImage> savedImages;
  final Map<int, List<String>> stagedImages;
  final bool readOnly;
  final VoidCallback? onChanged;
  final VoidCallback? onFinish;
  final void Function(int questionId)? onPickImages;
  final void Function(SpecVariableImage image)? onRemoveSavedImage;
  final void Function(int questionId, String path)? onRemoveStagedImage;

  const SpecVariablesEditor({
    super.key,
    required this.title,
    required this.questions,
    required this.drafts,
    this.savedImages = const [],
    this.stagedImages = const {},
    this.readOnly = false,
    this.onChanged,
    this.onFinish,
    this.onPickImages,
    this.onRemoveSavedImage,
    this.onRemoveStagedImage,
  });

  @override
  State<SpecVariablesEditor> createState() => _SpecVariablesEditorState();
}

class _SpecVariablesEditorState extends State<SpecVariablesEditor> {
  final Map<int, TextEditingController> _textControllers = {};
  final Map<int, TextEditingController> _numberControllers = {};
  final Map<int, FocusNode> _focusNodes = {};
  int? _focusedQuestionId;
  int _step = 0;
  bool _extrasOpen = false;

  bool get _isDark => ThemeService().isDarkMode;
  Color get _text => AppColors.text(_isDark);
  Color get _text2 => AppColors.textSecondary(_isDark);
  Color get _hint => AppColors.textHint(_isDark);
  Color get _gold => _isDark ? AppColors.gold : AppColors.goldDark;
  Color get _success =>
      _isDark ? AppColors.successLight : AppColors.success;
  Color get _warning =>
      _isDark ? AppColors.warningLight : AppColors.warning;

  List<SpecQuestion> get _catalog =>
      widget.questions.where(SpecRules.isCatalogVariable).toList();

  List<SpecQuestion> get _choices => widget.questions
      .where((q) =>
          !SpecRules.isCatalogVariable(q) &&
          SpecRules.groupOf(q) == 'الاختيارات')
      .toList();

  List<SpecQuestion> get _basicSizes => widget.questions
      .where((q) =>
          !SpecRules.isCatalogVariable(q) &&
          SpecRules.groupOf(q) == 'المقاس الأساسي')
      .toList();

  List<SpecQuestion> _extraGroup(String title) => widget.questions
      .where((q) =>
          !SpecRules.isCatalogVariable(q) && SpecRules.groupOf(q) == title)
      .toList();

  List<SpecQuestion> get _extras => [
        ..._extraGroup('مقاسات إضافية'),
        ..._extraGroup('المقاس الداخلي'),
        ..._extraGroup('المقاس الخارجي'),
      ];

  int get _totalSteps => _catalog.length + 1;
  bool get _isSizesStep => _step >= _catalog.length;

  @override
  void initState() {
    super.initState();
    _syncControllers();
    // عند الفتح بنقص قائم (إعادة فتح بعد رفض الحفظ مثلًا) نبدأ
    // من أول خطوة ناقصة كما في حالة الحارس بالمقترح المعتمد
    if (!widget.readOnly) {
      final first = _firstMissingIndex();
      if (first != null) _step = first;
    }
  }

  @override
  void didUpdateWidget(SpecVariablesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.questions, widget.questions) ||
        !identical(oldWidget.drafts, widget.drafts)) {
      _syncControllers();
    }
    if (_step > _totalSteps - 1) _step = _totalSteps - 1;
    if (_step < 0) _step = 0;
  }

  @override
  void dispose() {
    for (final c in _textControllers.values) {
      c.dispose();
    }
    for (final c in _numberControllers.values) {
      c.dispose();
    }
    for (final n in _focusNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  SpecAnswerDraft _draftFor(int questionId) {
    return widget.drafts.putIfAbsent(
      questionId,
      () => SpecAnswerDraft(questionId: questionId),
    );
  }

  void _syncControllers() {
    for (final q in widget.questions) {
      final draft = widget.drafts[q.questionId];
      if (q.isNumber) {
        final controller = _numberControllers.putIfAbsent(
          q.questionId,
          () => TextEditingController(),
        );
        final text = draft?.numberValue == null
            ? ''
            : _formatNumber(draft!.numberValue!);
        if (controller.text != text) controller.text = text;
      } else {
        final controller = _textControllers.putIfAbsent(
          q.questionId,
          () => TextEditingController(),
        );
        var text = draft?.textValue ?? '';
        if (text.isEmpty && draft?.optionId != null) {
          text = q.options
                  .where((o) => o.optionId == draft!.optionId)
                  .map((o) => o.optionNameAr)
                  .firstOrNull ??
              '';
        }
        if (controller.text != text) controller.text = text;
        _focusNodes.putIfAbsent(q.questionId, () {
          final node = FocusNode();
          node.addListener(() {
            if (node.hasFocus) {
              setState(() => _focusedQuestionId = q.questionId);
            } else if (_focusedQuestionId == q.questionId) {
              setState(() => _focusedQuestionId = null);
            }
          });
          return node;
        });
      }
    }
  }

  static String _formatNumber(double value) {
    return value == value.truncateToDouble()
        ? value.toInt().toString()
        : value.toString();
  }

  // كتابة نص متغير (SpecValueRows.WriteDraft): النص هو الحامل،
  // والاختيار يُربط عند تطابق القيمة مع خيار في القائمة،
  // و«لا يوجد» تلغي الاختيار دائمًا
  void _writeText(SpecQuestion q, String raw) {
    final draft = _draftFor(q.questionId);
    final text = raw.trim();
    if (text.isEmpty) {
      draft.textValue = null;
      draft.optionId = null;
    } else {
      draft.textValue = text;
      draft.optionId = SpecRules.isNone(text)
          ? null
          : q.options
              .where((o) =>
                  o.optionNameAr.toLowerCase() == text.toLowerCase())
              .map((o) => o.optionId)
              .firstOrNull;
    }
    widget.onChanged?.call();
  }

  void _pickSuggestion(SpecQuestion q, String value) {
    _textControllers[q.questionId]?.text = value;
    _writeText(q, value);
    setState(() {});
  }

  void _setNone(SpecQuestion q) {
    _textControllers[q.questionId]?.text = SpecRules.noneText;
    final draft = _draftFor(q.questionId);
    draft.textValue = SpecRules.noneText;
    draft.optionId = null;
    widget.onChanged?.call();
    setState(() {});
  }

  void _writeNumber(SpecQuestion q, String raw) {
    final draft = _draftFor(q.questionId);
    final text = raw.trim();
    draft.numberValue = text.isEmpty ? null : double.tryParse(text);
    widget.onChanged?.call();
  }

  // اختيار من قائمة (SpecFieldsEditor.SetOption): الاختيار
  // وحده يُحفظ، والنص يبقى فارغًا كما في بلازور
  void _writeOption(SpecQuestion q, int? optionId) {
    final draft = _draftFor(q.questionId);
    draft.optionId = optionId;
    draft.textValue = null;
    widget.onChanged?.call();
    setState(() {});
  }

  // ─── التنقّل والحارس ───

  bool _isAnswered(SpecQuestion q) {
    final text = widget.drafts[q.questionId]?.textValue;
    return text != null && text.trim().isNotEmpty;
  }

  int? _firstMissingIndex() {
    final catalog = _catalog;
    for (int i = 0; i < catalog.length; i++) {
      if (!_isAnswered(catalog[i])) return i;
    }
    return null;
  }

  void _goTo(int step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step.clamp(0, _totalSteps - 1));
  }

  void _jumpToFirstMissing() {
    final first = _firstMissingIndex();
    if (first != null) _goTo(first);
  }

  void _onFinishPressed() {
    // حارس بلازور داخل المحرر: لا إنهاء قبل اكتمال كل متغير —
    // القفز إلى أول خطوة ناقصة بدل الإنهاء
    if (_firstMissingIndex() != null) {
      _jumpToFirstMissing();
      return;
    }
    widget.onFinish?.call();
  }

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: _hint, fontSize: 12.5),
      filled: true,
      fillColor: AppColors.inputFill(_isDark),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  Widget _stateBadge(String? textValue) {
    final empty = textValue == null || textValue.trim().isEmpty;
    final none = !empty && SpecRules.isNone(textValue);
    final Color color = empty
        ? _warning
        : none
            ? _gold
            : _success;
    final String label = empty ? 'ناقص' : none ? 'لا يوجد' : 'مكتمل';
    final IconData icon = empty
        ? Icons.priority_high_rounded
        : none
            ? Icons.block_rounded
            : Icons.check_rounded;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
                color: color, fontSize: 10.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  List<SpecVariableImage> _savedOf(int questionId) =>
      widget.savedImages.where((i) => i.questionId == questionId).toList();

  List<String> _stagedOf(int questionId) =>
      widget.stagedImages[questionId] ?? const [];

  /// النص الفعّال المعروض في الحقل (النص المحفوظ أو اسم الخيار
  /// المرتبط كما يُزامَن في المتحكم)
  String _effectiveText(SpecQuestion q) {
    final draft = widget.drafts[q.questionId];
    final text = draft?.textValue;
    if (text != null && text.trim().isNotEmpty) return text;
    return _textControllers[q.questionId]?.text ?? '';
  }

  /// القيم المعروفة لمتغير: خيارات القائمة أولًا ثم الاقتراحات،
  /// بلا تكرار — تُصفّى بنص الحقل الحالي كما كانت الاقتراحات
  List<String> _knownValues(SpecQuestion q) {
    final seen = <String>{};
    final values = <String>[];
    for (final o in q.options) {
      final name = o.optionNameAr.trim();
      if (name.isNotEmpty && seen.add(name.toLowerCase())) values.add(name);
    }
    for (final s in q.suggestions) {
      final name = s.trim();
      if (name.isNotEmpty && seen.add(name.toLowerCase())) values.add(name);
    }
    final query = (_textControllers[q.questionId]?.text ?? '').trim();
    if (query.isNotEmpty && !SpecRules.isNone(query)) {
      return values
          .where((v) => v.toLowerCase().contains(query.toLowerCase()))
          .take(12)
          .toList();
    }
    return values.take(12).toList();
  }

  static String _countLabel(int count) {
    if (count == 1) return 'متغير واحد';
    if (count == 2) return 'متغيران';
    if (count >= 3 && count <= 10) return '$count متغيرات';
    return '$count متغيرًا';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.questions.isEmpty) return const SizedBox.shrink();
    final catalog = _catalog;
    final missing = SpecRules.missingNames(widget.questions, widget.drafts);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(),
        const SizedBox(height: 10),
        _buildProgress(catalog, missing),
        if (!widget.readOnly && missing.isNotEmpty) ...[
          const SizedBox(height: 10),
          _buildGuardBanner(missing),
        ],
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeOut,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.03, 0),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: KeyedSubtree(
            key: ValueKey<int>(_step),
            child: _isSizesStep
                ? _buildSizesStage(missing)
                : _buildVarStage(catalog[_step]),
          ),
        ),
        const SizedBox(height: 14),
        _buildNavBar(),
      ],
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(
          child: Text(
            widget.title,
            style: TextStyle(
                color: _text, fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _gold.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _gold.withValues(alpha: 0.35)),
          ),
          child: Text(
            '${_step + 1} من $_totalSteps',
            style: TextStyle(
                color: _gold, fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget _buildProgress(List<SpecQuestion> catalog, List<String> missing) {
    final stepName = _isSizesStep ? 'المقاسات' : catalog[_step].displayName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (int i = 0; i < _totalSteps; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: _segmentColor(i, catalog, missing),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'الخطوة ${_step + 1} — $stepName',
              style: TextStyle(
                  color: _gold, fontSize: 12, fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            Text(
              '${_countLabel(catalog.length)} + المقاسات',
              style: TextStyle(
                  color: _hint, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ],
    );
  }

  Color _segmentColor(
      int i, List<SpecQuestion> catalog, List<String> missing) {
    final bool done = i < catalog.length
        ? _isAnswered(catalog[i])
        : missing.isEmpty;
    if (done) return _gold;
    if (i == _step) return _gold.withValues(alpha: 0.45);
    return AppColors.inputFill(_isDark);
  }

  Widget _buildGuardBanner(List<String> missing) {
    return InkWell(
      onTap: _jumpToFirstMissing,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: _warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _warning.withValues(alpha: 0.45)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, size: 19, color: _warning),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                SpecRules.missingMessage('', missing),
                style: TextStyle(
                    color: _text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── مسرح المتغير ───

  Widget _buildVarStage(SpecQuestion q) {
    final draft = widget.drafts[q.questionId];
    final effective = _effectiveText(q);
    final answered = effective.trim().isNotEmpty;
    final known = _knownValues(q);
    final saved = _savedOf(q.questionId);
    final staged = _stagedOf(q.questionId);
    final imageCount = saved.length + staged.length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.surface(_isDark),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.cardBorder(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.inputFill(_isDark),
                  shape: BoxShape.circle,
                  border: Border.all(color: _gold, width: 1.4),
                ),
                child: Center(
                  child: Text(
                    '${_step + 1}',
                    style: TextStyle(
                        color: _gold,
                        fontSize: 17,
                        fontWeight: FontWeight.w900),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      q.displayName,
                      style: TextStyle(
                          color: _text,
                          fontSize: 20.5,
                          fontWeight: FontWeight.w900),
                    ),
                    Text(
                      q.options.isNotEmpty
                          ? 'اختر قيمة واحدة من القائمة'
                          : 'ابحث في الكتالوج أو اكتب قيمة جديدة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: _text2,
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              _stateBadge(draft?.textValue),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _textControllers[q.questionId],
            focusNode: _focusNodes[q.questionId],
            enabled: !widget.readOnly,
            style: TextStyle(color: _text, fontSize: 13.5),
            decoration: _fieldDecoration('ابحث في الكتالوج أو اكتب قيمة جديدة'),
            onChanged: (v) {
              _writeText(q, v);
              setState(() {});
            },
          ),
          if (answered) ...[
            const SizedBox(height: 14),
            _buildChosenPanel(q, effective),
          ],
          if (known.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'الخيارات',
              style: TextStyle(
                  color: _text2, fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 9),
            _buildChipsGrid(q, known, effective),
          ],
          const SizedBox(height: 16),
          _buildImagesSection(q, saved, staged, imageCount),
        ],
      ),
    );
  }

  Widget _buildChosenPanel(SpecQuestion q, String value) {
    final none = SpecRules.isNone(value);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.inputFill(_isDark),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'القيمة المختارة',
                  style: TextStyle(
                      color: _text2, fontSize: 11, fontWeight: FontWeight.w600),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: _text,
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                      height: 1.3),
                ),
              ],
            ),
          ),
          Icon(
            none ? Icons.block_rounded : Icons.check_circle_rounded,
            size: 27,
            color: _gold,
          ),
        ],
      ),
    );
  }

  /// شبكة الرقائق الكبيرة: خياران في كل صف (52px) و«لا يوجد»
  /// رقاقة أخيرة مميزة بأيقونة منع
  Widget _buildChipsGrid(SpecQuestion q, List<String> known, String current) {
    final items = <(String, bool, bool)>[
      for (final v in known)
        (v, current.trim().toLowerCase() == v.toLowerCase(), false),
      (SpecRules.noneText, SpecRules.isNone(current), true),
    ];
    final rows = <Widget>[];
    for (int i = 0; i < items.length; i += 2) {
      final a = items[i];
      final b = i + 1 < items.length ? items[i + 1] : null;
      rows.add(Row(
        children: [
          Expanded(child: _bigChip(q, a.$1, a.$2, a.$3)),
          const SizedBox(width: 10),
          Expanded(
            child: b == null
                ? const SizedBox.shrink()
                : _bigChip(q, b.$1, b.$2, b.$3),
          ),
        ],
      ));
      if (i + 2 < items.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }

  Widget _bigChip(SpecQuestion q, String label, bool selected, bool isNone) {
    return InkWell(
      onTap: widget.readOnly
          ? null
          : () => isNone ? _setNone(q) : _pickSuggestion(q, label),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.inputFill(_isDark) : null,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? _gold : AppColors.divider(_isDark),
            width: selected ? 1.5 : 1.1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isNone) ...[
              Icon(Icons.block_rounded,
                  size: 17, color: selected ? _gold : _text2),
              const SizedBox(width: 6),
            ] else if (selected) ...[
              Icon(Icons.check_rounded, size: 17, color: _gold),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? _text : _text2,
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagesSection(
    SpecQuestion q,
    List<SpecVariableImage> saved,
    List<String> staged,
    int imageCount,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'صور المتغير',
              style: TextStyle(
                  color: _text2, fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: AppColors.inputFill(_isDark),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                'اختياري',
                style: TextStyle(
                    color: _text2, fontSize: 10.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final img in saved)
              _imageThumb(
                image: Image.network(
                  img.fullUrl,
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: 56,
                    height: 56,
                    color: AppColors.inputFill(_isDark),
                    child: Icon(Icons.broken_image_outlined,
                        size: 18, color: _text2),
                  ),
                ),
                onRemove: widget.readOnly
                    ? null
                    : () => widget.onRemoveSavedImage?.call(img),
              ),
            for (final path in staged)
              _imageThumb(
                image: Image.file(
                  File(path),
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: 56,
                    height: 56,
                    color: AppColors.inputFill(_isDark),
                    child: Icon(Icons.image_outlined, size: 18, color: _text2),
                  ),
                ),
                onRemove: widget.readOnly
                    ? null
                    : () => widget.onRemoveStagedImage?.call(q.questionId, path),
              ),
            if (!widget.readOnly)
              InkWell(
                onTap: () => widget.onPickImages?.call(q.questionId),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _gold.withValues(alpha: 0.55)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined,
                          size: 19, color: _gold),
                      const SizedBox(height: 2),
                      Text(
                        'صورة',
                        style: TextStyle(
                            color: _gold,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          imageCount == 0
              ? 'إرفاق صورة لهذا المتغير اختياري'
              : imageCount == 1
                  ? 'صورة واحدة مرفقة بهذا المتغير'
                  : imageCount == 2
                      ? 'صورتان مرفقتان بهذا المتغير'
                      : '$imageCount صور مرفقة بهذا المتغير',
          style: TextStyle(color: _text2, fontSize: 11.5),
        ),
      ],
    );
  }

  Widget _imageThumb({required Widget image, VoidCallback? onRemove}) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(width: 56, height: 56, child: image),
        ),
        if (onRemove != null)
          Positioned(
            top: 2,
            left: 2,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  color: AppColors.error,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, color: Colors.white, size: 11),
              ),
            ),
          ),
      ],
    );
  }

  // ─── خطوة المقاسات الختامية ───

  Widget _buildSizesStage(List<String> missing) {
    final catalog = _catalog;
    final answered = catalog.where(_isAnswered).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (missing.isEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: BoxDecoration(
              color: _success.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _success.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_rounded, size: 19, color: _success),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'اكتملت كل المتغيرات — $answered من ${catalog.length}. راجع المقاسات ثم احفظ.',
                    style: TextStyle(
                        color: _text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          decoration: BoxDecoration(
            color: AppColors.surface(_isDark),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.cardBorder(_isDark)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.straighten_rounded, size: 20, color: _gold),
                  const SizedBox(width: 8),
                  Text(
                    'المقاس الأساسي',
                    style: TextStyle(
                        color: _text,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  Text(
                    'الأبعاد بالسنتيمتر',
                    style: TextStyle(
                        color: _hint,
                        fontSize: 11,
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              if (_basicSizes.isNotEmpty) ...[
                const SizedBox(height: 6),
                _buildSchematic(),
                for (final q in _choices) _buildChoiceField(q),
                const SizedBox(height: 4),
                _buildDimTiles(_basicSizes),
              ],
              if (_extras.isNotEmpty) ...[
                const SizedBox(height: 6),
                Divider(color: AppColors.divider(_isDark), height: 1),
                const SizedBox(height: 4),
                _buildExtrasRow(),
                if (_extrasOpen) _buildExtrasContent(),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// الرسم التخطيطي للأبعاد: مستطيل بخطّي قياس (الطول أعلى
  /// والعرض جانبيًا) من قيم المسودات الحالية
  Widget _buildSchematic() {
    SpecQuestion? byName(String name) {
      for (final q in _basicSizes) {
        if (q.questionNameAr.trim() == name) return q;
      }
      return null;
    }

    final lengthQ = byName('الطول');
    final widthQ = byName('العرض');
    if (lengthQ == null || widthQ == null) return const SizedBox.shrink();
    final length = widget.drafts[lengthQ.questionId]?.numberValue;
    final width = widget.drafts[widthQ.questionId]?.numberValue;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(
        height: 128,
        child: CustomPaint(
          painter: _DimSchematicPainter(
            lengthLabel:
                'الطول${length != null ? ' ${_formatNumber(length)}' : ''}',
            widthLabel:
                'العرض${width != null ? ' ${_formatNumber(width)}' : ''}',
            lineColor: _hint,
            borderColor: AppColors.cardBorder(_isDark),
            pillColor: AppColors.surface(_isDark),
            labelColor: _gold,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }

  Widget _buildChoiceField(SpecQuestion q) {
    final draft = widget.drafts[q.questionId];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            q.displayName,
            style: TextStyle(
                color: _text2, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (q.isChoice && q.options.isNotEmpty && q.options.length <= 8)
            _buildOptionChips(q, draft)
          else if (q.isChoice && q.options.isNotEmpty)
            DropdownButtonFormField<int?>(
              initialValue: draft?.optionId,
              isExpanded: true,
              decoration: _fieldDecoration('اختر'),
              dropdownColor: AppColors.surface(_isDark),
              style: TextStyle(color: _text, fontSize: 13.5),
              items: [
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text('اختر',
                      style: TextStyle(color: _text2, fontSize: 13)),
                ),
                for (final o in q.options)
                  DropdownMenuItem<int?>(
                    value: o.optionId,
                    child: Text(o.optionNameAr),
                  ),
              ],
              onChanged:
                  widget.readOnly ? null : (value) => _writeOption(q, value),
            )
          else
            TextField(
              controller: _textControllers[q.questionId],
              focusNode: _focusNodes[q.questionId],
              enabled: !widget.readOnly,
              style: TextStyle(color: _text, fontSize: 13.5),
              decoration: _fieldDecoration('اكتب القيمة'),
              onChanged: (v) {
                _writeText(q, v);
                setState(() {});
              },
            ),
        ],
      ),
    );
  }

  /// رقائق الاختيار المصغّرة (44px) كما في خطوة المقاسات بالمقترح
  Widget _buildOptionChips(SpecQuestion q, SpecAnswerDraft? draft) {
    Widget chip(SpecOption o) {
      final selected = draft?.optionId == o.optionId;
      return InkWell(
        onTap: widget.readOnly
            ? null
            : () => _writeOption(q, selected ? null : o.optionId),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? AppColors.inputFill(_isDark) : null,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? _gold : AppColors.divider(_isDark),
              width: selected ? 1.5 : 1.1,
            ),
          ),
          child: Center(
            child: Text(
              o.optionNameAr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? _text : _text2,
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    if (q.options.length <= 4) {
      return Row(
        children: [
          for (int i = 0; i < q.options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: chip(q.options[i])),
          ],
        ],
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [for (final o in q.options) chip(o)],
    );
  }

  /// بلاطات الأبعاد القابلة للتحرير: بلاطتان في كل صف، الاسم
  /// أعلى والقيمة بخط عريض والوحدة لاحقة
  Widget _buildDimTiles(List<SpecQuestion> questions) {
    final rows = <Widget>[];
    for (int i = 0; i < questions.length; i += 2) {
      final a = questions[i];
      final b = i + 1 < questions.length ? questions[i + 1] : null;
      rows.add(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _dimTile(a)),
          const SizedBox(width: 10),
          Expanded(child: b == null ? const SizedBox.shrink() : _dimTile(b)),
        ],
      ));
      if (i + 2 < questions.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }

  Widget _dimTile(SpecQuestion q) {
    final unit = (q.unitName != null && q.unitName!.trim().isNotEmpty)
        ? q.unitName!.trim()
        : 'سم';
    final value = widget.drafts[q.questionId]?.numberValue;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.inputFill(_isDark),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            q.displayName,
            style: TextStyle(
                color: _text2, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: widget.readOnly
                    ? Text(
                        value != null ? _formatNumber(value) : 'غير مُدخل',
                        style: TextStyle(
                          color: value != null ? _text : _hint,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          height: 1.3,
                        ),
                      )
                    : TextField(
                        controller: _numberControllers[q.questionId],
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        style: TextStyle(
                            color: _text,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            height: 1.3),
                        decoration: InputDecoration(
                          hintText: 'غير مُدخل',
                          hintStyle: TextStyle(
                              color: _hint,
                              fontSize: 15,
                              fontWeight: FontWeight.w700),
                          isDense: true,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: (v) => _writeNumber(q, v),
                      ),
              ),
              const SizedBox(width: 6),
              Text(
                unit,
                style: TextStyle(
                    color: _hint, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExtrasRow() {
    final filled = _extras
        .where((q) => widget.drafts[q.questionId]?.numberValue != null)
        .toList();
    final emptyCount = _extras.length - filled.length;
    String? firstSummary;
    if (filled.isNotEmpty) {
      final q = filled.first;
      final unit = (q.unitName != null && q.unitName!.trim().isNotEmpty)
          ? ' ${q.unitName!.trim()}'
          : '';
      firstSummary =
          '${q.displayName} ${_formatNumber(widget.drafts[q.questionId]!.numberValue!)}$unit';
    }
    return InkWell(
      onTap: () => setState(() => _extrasOpen = !_extrasOpen),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              _extrasOpen
                  ? Icons.unfold_less_rounded
                  : Icons.unfold_more_rounded,
              size: 18,
              color: _text2,
            ),
            const SizedBox(width: 7),
            Text(
              'مقاسات إضافية',
              style: TextStyle(
                  color: _text, fontSize: 13, fontWeight: FontWeight.w700),
            ),
            if (firstSummary != null) ...[
              const SizedBox(width: 8),
              Text(
                firstSummary,
                style: TextStyle(
                    color: _gold, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ],
            const Spacer(),
            Text(
              emptyCount > 0 ? '$emptyCount أخرى فارغة' : 'كلها مُدخلة',
              style: TextStyle(
                  color: _hint, fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExtrasContent() {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final groupTitle in [
            'مقاسات إضافية',
            'المقاس الداخلي',
            'المقاس الخارجي',
          ])
            if (_extraGroup(groupTitle).isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8, top: 4),
                child: Row(
                  children: [
                    Icon(Icons.straighten_rounded, size: 17, color: _gold),
                    const SizedBox(width: 7),
                    Text(
                      groupTitle,
                      style: TextStyle(
                          color: _text,
                          fontSize: 13,
                          fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              _buildNumberGrid(_extraGroup(groupTitle)),
              const SizedBox(height: 6),
            ],
        ],
      ),
    );
  }

  Widget _buildNumberGrid(List<SpecQuestion> questions) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            for (final q in questions)
              SizedBox(width: width, child: _buildNumberField(q)),
          ],
        );
      },
    );
  }

  Widget _buildNumberField(SpecQuestion q) {
    final label = (q.unitName != null && q.unitName!.trim().isNotEmpty)
        ? '${q.displayName} (${q.unitName})'
        : q.displayName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                color: _text2, fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 5),
        TextField(
          controller: _numberControllers[q.questionId],
          enabled: !widget.readOnly,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(color: _text, fontSize: 13.5),
          decoration: _fieldDecoration('0'),
          onChanged: (v) => _writeNumber(q, v),
        ),
      ],
    );
  }

  // ─── شريط التنقّل الكحلي ───

  Widget _buildNavBar() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(child: _prevButton()),
          if (!(_isSizesStep && widget.readOnly)) ...[
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _isSizesStep
                  ? _primaryPill(
                      label: 'حفظ المتغيرات',
                      icon: Icons.check_rounded,
                      onTap: _onFinishPressed,
                    )
                  : _primaryPill(
                      label: 'التالي',
                      icon: Icons.arrow_back_rounded,
                      onTap: () => _goTo(_step + 1),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _prevButton() {
    final enabled = _step > 0;
    return InkWell(
      onTap: enabled ? () => _goTo(_step - 1) : null,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: enabled
                ? AppColors.gold.withValues(alpha: 0.5)
                : Colors.white24,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.arrow_forward_rounded,
              size: 18,
              color: enabled ? Colors.white : Colors.white38,
            ),
            const SizedBox(width: 7),
            Text(
              'السابق',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: enabled ? Colors.white : Colors.white38,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _primaryPill({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final onGold = _isDark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: AppColors.buttonGradient(_isDark),
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          border: _isDark
              ? null
              : Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: onGold ? AppColors.navy : Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              icon,
              size: 19,
              color: onGold ? AppColors.navy : Colors.white,
            ),
          ],
        ),
      ),
    );
  }
}

/// رسّام الرسم التخطيطي للأبعاد: مستطيل سطح القطعة بخطّ قياس
/// علوي للطول (بملصق وسطي) وخطّ قياس جانبي للعرض (بملصق مدوّر)
class _DimSchematicPainter extends CustomPainter {
  final String lengthLabel;
  final String widthLabel;
  final Color lineColor;
  final Color borderColor;
  final Color pillColor;
  final Color labelColor;

  const _DimSchematicPainter({
    required this.lengthLabel,
    required this.widthLabel,
    required this.lineColor,
    required this.borderColor,
    required this.pillColor,
    required this.labelColor,
  });

  TextPainter _labelPainter(String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: labelColor,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.rtl,
      maxLines: 1,
    );
    painter.layout();
    return painter;
  }

  void _drawPill(Canvas canvas, Offset center, TextPainter painter) {
    final w = painter.width + 16;
    final h = painter.height + 6;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: w, height: h),
      const Radius.circular(99),
    );
    canvas.drawRRect(rect, Paint()..color = pillColor);
    canvas.drawRRect(
      rect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    const topGutter = 24.0;
    const leftGutter = 30.0;
    final rect = Rect.fromLTRB(
      leftGutter,
      topGutter,
      size.width,
      size.height - 4,
    );
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1;
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // خطّ قياس الطول أعلى المستطيل مع علامتين طرفيتين
    const topY = 11.0;
    canvas.drawLine(
        Offset(rect.left, topY), Offset(rect.right, topY), linePaint);
    canvas.drawLine(
        Offset(rect.left, topY - 4), Offset(rect.left, topY + 4), linePaint);
    canvas.drawLine(
        Offset(rect.right, topY - 4), Offset(rect.right, topY + 4), linePaint);
    canvas.drawLine(Offset(rect.left, topY + 4), Offset(rect.left, rect.top),
        linePaint);
    canvas.drawLine(Offset(rect.right, topY + 4),
        Offset(rect.right, rect.top), linePaint);

    // خطّ قياس العرض يسار المستطيل مع علامتين طرفيتين
    const leftX = 13.0;
    canvas.drawLine(
        Offset(leftX, rect.top), Offset(leftX, rect.bottom), linePaint);
    canvas.drawLine(
        Offset(leftX - 4, rect.top), Offset(leftX + 4, rect.top), linePaint);
    canvas.drawLine(Offset(leftX - 4, rect.bottom),
        Offset(leftX + 4, rect.bottom), linePaint);
    canvas.drawLine(Offset(leftX + 4, rect.top),
        Offset(rect.left, rect.top), linePaint);
    canvas.drawLine(Offset(leftX + 4, rect.bottom),
        Offset(rect.left, rect.bottom), linePaint);

    // جسم المستطيل
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      borderPaint,
    );

    // الملصقان
    _drawPill(
      canvas,
      Offset(rect.center.dx, topY),
      _labelPainter(lengthLabel),
    );
    final widthPainter = _labelPainter(widthLabel);
    canvas.save();
    canvas.translate(leftX, rect.center.dy);
    canvas.rotate(-1.5708);
    _drawPill(canvas, Offset.zero, widthPainter);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DimSchematicPainter oldDelegate) {
    return lengthLabel != oldDelegate.lengthLabel ||
        widthLabel != oldDelegate.widthLabel ||
        lineColor != oldDelegate.lineColor ||
        borderColor != oldDelegate.borderColor ||
        pillColor != oldDelegate.pillColor ||
        labelColor != oldDelegate.labelColor;
  }
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}
