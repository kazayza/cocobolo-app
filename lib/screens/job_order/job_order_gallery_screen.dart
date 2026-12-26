import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_order_module_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import '../manufacturing/manufacturing_common.dart';

/// معرض صور Job Order (بند بيومى 5) — صور معنونة بوضوح
/// (عينة، رسم 2D، صورة 3D، تصميم تصنيع، صورة نهائية) مع
/// المقاسات والملاحظات وشرح مساعدة وزر واضح «إضافة صور».
///
/// النموذج الثابت من الخادم: صورة 3D واحدة مطلوبة لكل منتج
/// والمعرض الإضافي اختياري، ولكل مكوّن رسم 2D وتصميم تصنيع
/// مطلوبان والصورة النهائية اختيارية. لا خانة «مرجع إضافي»
/// ولا خانة صورة رئيسية مطلوبة منفصلة، وصور الكتالوج
/// اقتراحات فقط حتى يعتمدها المهندس على هذا الجوب أوردر.
/// الإضافة والاعتماد والحذف بصلاحية الخادم (canEdit) وحدها.
class JobOrderGalleryScreen extends StatefulWidget {
  final int invoiceId;
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const JobOrderGalleryScreen({
    super.key,
    required this.invoiceId,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<JobOrderGalleryScreen> createState() => _JobOrderGalleryScreenState();
}

class _JobOrderGalleryScreenState extends State<JobOrderGalleryScreen> {
  final JobOrderModuleService _service = JobOrderModuleService();

  Map<String, dynamic> _data = {};
  bool _loading = true;
  String? _error;
  bool _busy = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;
  Map<String, dynamic> get _invoice => mMap(_data['invoice']);
  Map<String, dynamic> get _people => mMap(_data['people']);
  Map<String, dynamic> get _summary => mMap(_data['summary']);
  Map<String, dynamic> get _permissions => mMap(_data['permissions']);
  Map<String, dynamic>? get _sample =>
      _data['sample'] is Map ? mMap(_data['sample']) : null;
  List<Map<String, dynamic>> get _products => mList(_data['products']);
  bool get _canEdit => mBool(_permissions['canEdit']);
  List<String> get _help => ((_data['help'] as List?) ?? const [])
      .map((line) => line.toString())
      .where((line) => line.trim().isNotEmpty)
      .toList();

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getGallery(widget.invoiceId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<Map<String, dynamic>> Function() action) async {
    if (_busy || _isDebug) return;
    setState(() => _busy = true);
    try {
      final res = await action();
      if (!mounted) return;
      mSnack(context, mStr(res['message'], 'تم التسجيل.'));
      if (res['gallery'] is Map) {
        setState(() => _data = mMap(res['gallery']));
      } else {
        await _load();
      }
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// زر «إضافة صور»: اختيار المنتج أو المكوّن ونوع الصورة
  /// المعنون ومقاساتها وملاحظاتها ومصدرها، ثم الرفع. الخانة
  /// التي ضُغط منها الزر تأتي مختارة مسبقًا.
  Future<void> _addImages({
    Map<String, dynamic>? product,
    Map<String, dynamic>? component,
    String? kind,
  }) async {
    if (!_canEdit) {
      mSnack(
        context,
        'إضافة الصور واعتماد اقتراحات الكتالوج لمهندس التصميم '
        'أو التنفيذ المسند أو بالدور عند فراغ المقعد، أو الأدمن.',
        error: true,
      );
      return;
    }
    final choice = await showDialog<_AddChoice>(
      context: context,
      builder: (_) => _AddImageDialog(
        products: _products,
        initialProductId: product == null ? null : mInt(product['productId']),
        initialComponentId:
            component == null ? null : mInt(component['componentId']),
        initialKind: kind,
      ),
    );
    if (choice == null || !mounted) return;
    final picked = await ImagePicker().pickImage(
      source: choice.source,
      maxWidth: 2400,
      imageQuality: 88,
    );
    if (picked == null || !mounted) return;
    await _run(
      () => _service.addGalleryImage(
        widget.invoiceId,
        productId: choice.productId,
        componentId: choice.componentId,
        kind: choice.kind,
        filePath: picked.path,
        note: choice.note,
        dimensions: choice.dimensions,
      ),
    );
  }

  Future<void> _approveSuggestion({
    required Map<String, dynamic> product,
    Map<String, dynamic>? component,
    required Map<String, dynamic> suggestion,
    required String kindLabel,
  }) async {
    final fields = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _ApproveDialog(
        title: 'اعتماد اقتراح الكتالوج — $kindLabel',
        subtitle: component == null
            ? mStr(product['name'], 'منتج')
            : '${mStr(product['name'])} — ${mStr(component['name'])}',
      ),
    );
    if (fields == null || !mounted) return;
    await _run(
      () => _service.approveCatalogImage(
        widget.invoiceId,
        productId: mInt(product['productId']),
        componentId:
            component == null ? null : mInt(component['componentId']),
        catalogImageId: suggestion['catalogImageId'] == null
            ? null
            : mInt(suggestion['catalogImageId']),
        componentImageId: suggestion['componentImageId'] == null
            ? null
            : mInt(suggestion['componentImageId']),
        note: fields.$1,
        dimensions: fields.$2,
      ),
    );
  }

  Future<void> _deleteImage(Map<String, dynamic> image) async {
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.delete_outline_rounded,
      title: 'حذف صورة المعرض',
      subtitle: mStr(image['kindLabel'], 'صورة'),
      message: 'سيتم حذف هذه الصورة من معرض هذا الجوب أوردر، '
          'وصور الكتالوج الأصلية كما هي. إن كانت مطلوبة '
          'ستعود ناقصة في العدّ وفي «مهامي». متابعة؟',
      confirmLabel: 'حذف',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await _run(
      () => _service.deleteGalleryImage(
        widget.invoiceId,
        mInt(image['galleryImageId']),
      ),
    );
  }

  void _openViewer(String title, Map<String, dynamic> image) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _GalleryImageViewer(title: title, image: image),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final missing = mInt(_summary['missingCount']);
    final required = mInt(_summary['requiredCount']);
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'معرض صور الجوب أوردر',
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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 64),
                child: AppLoading(message: 'جارٍ تحميل معرض الصور…'),
              )
            else if (_error != null)
              AppError(message: _error!, onRetry: _load)
            else ...[
              mAnchor(
                context,
                icon: Icons.photo_library_rounded,
                title: 'معرض صور Job Order — '
                    '${mStr(_invoice['invoiceNumber'])}',
                subtitle: [
                  mStr(_invoice['partyName']),
                  mStr(_invoice['partyPhone']),
                ].where((s) => s.isNotEmpty).join(' · '),
                trailing: StatusBadge(
                  label: missing == 0
                      ? 'المطلوب مكتمل'
                      : 'ناقص $missing من $required',
                  color: missing == 0
                      ? AppColors.classicSuccess(isDark)
                      : AppColors.classicError(isDark),
                  icon: missing == 0
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  small: true,
                ),
              ),
              const SizedBox(height: 12),
              _helpCard(isDark),
              const SizedBox(height: 12),
              _summaryCard(isDark),
              if (_sample != null) ...[
                const SizedBox(height: 12),
                _sampleCard(isDark, _sample!),
              ],
              const SizedBox(height: 16),
              AppSectionHeader(
                title: 'منتجات الجوب أوردر ومكوناتها',
                subtitle: 'كل صورة بعنوان نوعها ومقاساتها وملاحظاتها',
                icon: Icons.chair_rounded,
                accent: AppColors.classicGold(isDark),
              ),
              const SizedBox(height: 10),
              if (_products.isEmpty)
                const AppEmpty(
                  message: 'الفاتورة لا تحتوي على منتجات',
                  icon: Icons.chair_rounded,
                )
              else
                for (final product in _products) ...[
                  _productCard(isDark, product),
                  const SizedBox(height: 12),
                ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _helpCard(bool isDark) {
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'شرح المعرض',
            subtitle: 'النموذج الثابت للصور المطلوبة والاختيارية',
            icon: Icons.help_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 8),
          for (final line in _help)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 17,
                    color: AppColors.classicGold(isDark),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      line,
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        height: 1.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          if (_canEdit)
            GoldButton(
              label: 'إضافة صور',
              icon: Icons.add_a_photo_rounded,
              onPressed: _busy ? null : () => _addImages(),
            )
          else
            Text(
              'العرض فقط لحسابك. الإضافة واعتماد اقتراحات '
              'الكتالوج لمهندس التصميم '
              '(${mStr(_people['designName'], 'لم يُستلم')}) '
              'أو مهندس التنفيذ '
              '(${mStr(_people['executionName'], 'لم يُستلم')}) '
              'المسند أو بالدور عند فراغ المقعد، أو الأدمن.',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicWarning(isDark),
                fontWeight: FontWeight.w700,
                height: 1.6,
              ),
            ),
        ],
      ),
    );
  }

  Widget _summaryCard(bool isDark) {
    final missing = mInt(_summary['missingCount']);
    final required = mInt(_summary['requiredCount']);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'اكتمال الصور المطلوبة',
            subtitle: missing == 0
                ? 'كل المطلوب معتمد على هذا الجوب أوردر'
                : 'الناقص يظهر في «مهامي» للمهندسين حتى يكتمل',
            icon: Icons.fact_check_rounded,
            accent: AppColors.classicGold(isDark),
            trailing: StatusBadge(
              label: '${required - missing} من $required',
              color: missing == 0
                  ? AppColors.classicSuccess(isDark)
                  : AppColors.classicWarning(isDark),
              small: true,
            ),
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'مهندس التصميم',
              mStr(_people['designName'], 'لم يُستلم')),
          mInfoLine(context, isDark, 'مهندس التنفيذ',
              mStr(_people['executionName'], 'لم يُستلم')),
          if (mStr(_summary['missingText']).isNotEmpty)
            mInfoLine(
              context,
              isDark,
              'الصور الناقصة',
              mStr(_summary['missingText']),
              strong: true,
            ),
        ],
      ),
    );
  }

  /// عينة أمر التنفيذ القائمة معنونة «عينة» كما هي، بلا
  /// ازدواج مع صور العينة الإضافية في معرض كل منتج.
  Widget _sampleCard(bool isDark, Map<String, dynamic> sample) {
    final url = JobOrderModuleService.imageUrl(sample['imagePath']);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'عينة',
            subtitle: 'عينة أمر التنفيذ المسجلة على الأمر نفسه',
            icon: Icons.inventory_2_rounded,
            accent: AppColors.classicGold(isDark),
            trailing: StatusBadge(
              label: mBool(sample['required']) ? 'مطلوبة' : 'غير مطلوبة',
              color: mBool(sample['required'])
                  ? AppColors.classicWarning(isDark)
                  : AppColors.classicInfo(isDark),
              small: true,
            ),
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'الحالة', mStr(sample['stateText'])),
          mInfoLine(context, isDark, 'وصف العينة', mStr(sample['note'])),
          mInfoLine(context, isDark, 'المسؤول',
              mStr(sample['responsibleName'])),
          if (mStr(sample['dueAt']).isNotEmpty)
            mInfoLine(context, isDark, 'موعد الاعتماد',
                mDateTimeText(sample['dueAt'])),
          if (mStr(sample['deliveredAt']).isNotEmpty)
            mInfoLine(context, isDark, 'سُلّمت في',
                mDateTimeText(sample['deliveredAt'])),
          if (url.isNotEmpty) ...[
            const SizedBox(height: 8),
            _imageBox(
              isDark,
              url,
              'عينة',
              height: 180,
              onTap: () => _openViewer('عينة', {
                'kindLabel': 'عينة',
                'url': url,
                'note': sample['note'],
              }),
            ),
          ],
        ],
      ),
    );
  }

  Widget _productCard(bool isDark, Map<String, dynamic> product) {
    final textTheme = Theme.of(context).textTheme;
    final images = mList(product['images']);
    final threeD = product['threeD'] is Map ? mMap(product['threeD']) : null;
    final extra = images.where((img) => mStr(img['kind']) != 'ThreeD').toList();
    final missing = mInt(product['missingCount']);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: mStr(product['name'], 'منتج'),
            subtitle: 'كود ${mStr(product['code'])} · '
                'الكمية ${mStr(product['quantityText'])}',
            icon: Icons.chair_rounded,
            accent: AppColors.classicGold(isDark),
            trailing: StatusBadge(
              label: missing == 0 ? 'مكتمل' : 'ناقص $missing',
              color: missing == 0
                  ? AppColors.classicSuccess(isDark)
                  : AppColors.classicError(isDark),
              small: true,
            ),
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'المقاس', mStr(product['size'])),
          mInfoLine(context, isDark, 'المتغيرات', mStr(product['variables'])),
          mInfoLine(context, isDark, 'الاستبعادات',
              mStr(product['exclusions'])),
          mInfoLine(context, isDark, 'الوصف', mStr(product['description'])),
          mInfoLine(context, isDark, 'ملاحظات التصنيع',
              mStr(product['manufacturingDescription'])),
          if ((product['missingLabels'] as List?)?.isNotEmpty == true)
            mInfoLine(
              context,
              isDark,
              'ناقص المنتج',
              (product['missingLabels'] as List).join('، '),
              strong: true,
            ),
          const SizedBox(height: 12),
          _slot(
            isDark,
            title: 'صورة 3D',
            icon: Icons.view_in_ar_rounded,
            required: true,
            complete: threeD != null,
            emptyText: 'لا توجد صورة 3D معتمدة لهذا المنتج بعد. '
                'اعتمد اقتراحًا من الكتالوج أو أضف صورة 3D جديدة.',
            images: threeD == null ? const [] : [threeD],
            suggestions: mList(product['suggestions']),
            suggestionKindLabel: 'صورة 3D',
            onAdd: () => _addImages(product: product, kind: 'ThreeD'),
            onApprove: (suggestion) => _approveSuggestion(
              product: product,
              suggestion: suggestion,
              kindLabel: 'صورة 3D',
            ),
          ),
          const SizedBox(height: 14),
          _slot(
            isDark,
            title: 'المعرض الإضافي — عينة وصورة نهائية',
            icon: Icons.photo_library_rounded,
            required: false,
            complete: extra.isNotEmpty,
            emptyText: 'لا صور إضافية معنونة لهذا المنتج. '
                'العينة والصورة النهائية الإضافية اختياريتان.',
            images: extra,
            suggestions: const [],
            suggestionKindLabel: '',
            onAdd: () => _addImages(product: product, kind: 'Final'),
            onApprove: null,
          ),
          for (final component in mList(product['components'])) ...[
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            _componentSection(isDark, product, component, textTheme),
          ],
        ],
      ),
    );
  }

  Widget _componentSection(
    bool isDark,
    Map<String, dynamic> product,
    Map<String, dynamic> component,
    TextTheme textTheme,
  ) {
    final images = mList(component['images']);
    final suggestions = mList(component['suggestions']);
    List<Map<String, dynamic>> byKind(String kind) =>
        images.where((img) => mStr(img['kind']) == kind).toList();
    List<Map<String, dynamic>> suggestionsByKind(String kind) =>
        suggestions.where((img) => mStr(img['kind']) == kind).toList();
    final missing = mInt(component['missingCount']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.extension_rounded,
              size: 20,
              color: AppColors.classicGold(isDark),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${mStr(component['name'], 'مكوّن')} × '
                '${mStr(component['quantityText'])}',
                style: textTheme.titleMedium?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
            StatusBadge(
              label: missing == 0 ? 'مكتمل' : 'ناقص $missing',
              color: missing == 0
                  ? AppColors.classicSuccess(isDark)
                  : AppColors.classicError(isDark),
              small: true,
            ),
          ],
        ),
        const SizedBox(height: 6),
        mInfoLine(context, isDark, 'المقاس', mStr(component['size'])),
        mInfoLine(context, isDark, 'المتغيرات', mStr(component['variables'])),
        mInfoLine(context, isDark, 'الاستبعادات',
            mStr(component['exclusions'])),
        mInfoLine(context, isDark, 'المنتج المرتبط',
            mStr(component['linkedProductName'])),
        mInfoLine(context, isDark, 'ملاحظة المواصفات',
            mStr(component['specNote'])),
        if ((component['missingLabels'] as List?)?.isNotEmpty == true)
          mInfoLine(
            context,
            isDark,
            'ناقص المكوّن',
            (component['missingLabels'] as List).join('، '),
            strong: true,
          ),
        const SizedBox(height: 12),
        _slot(
          isDark,
          title: 'رسم 2D',
          icon: Icons.architecture_rounded,
          required: true,
          complete: byKind('Drawing').isNotEmpty,
          emptyText: 'لا يوجد رسم 2D معتمد لهذا المكوّن بعد. '
              'اعتمد اقتراح الكتالوج أو أضف رسمًا جديدًا بمقاساته.',
          images: byKind('Drawing'),
          suggestions: suggestionsByKind('Drawing'),
          suggestionKindLabel: 'رسم 2D',
          onAdd: () => _addImages(
            product: product,
            component: component,
            kind: 'Drawing',
          ),
          onApprove: (suggestion) => _approveSuggestion(
            product: product,
            component: component,
            suggestion: suggestion,
            kindLabel: 'رسم 2D',
          ),
        ),
        const SizedBox(height: 14),
        _slot(
          isDark,
          title: 'تصميم تصنيع',
          icon: Icons.precision_manufacturing_rounded,
          required: true,
          complete: byKind('Manufacturing').isNotEmpty,
          emptyText: 'لا يوجد تصميم تصنيع معتمد لهذا المكوّن بعد. '
              'اعتمد اقتراح الكتالوج أو أضف تصميمًا جديدًا بملاحظاته.',
          images: byKind('Manufacturing'),
          suggestions: suggestionsByKind('Manufacturing'),
          suggestionKindLabel: 'تصميم تصنيع',
          onAdd: () => _addImages(
            product: product,
            component: component,
            kind: 'Manufacturing',
          ),
          onApprove: (suggestion) => _approveSuggestion(
            product: product,
            component: component,
            suggestion: suggestion,
            kindLabel: 'تصميم تصنيع',
          ),
        ),
        const SizedBox(height: 14),
        _slot(
          isDark,
          title: 'صورة نهائية',
          icon: Icons.photo_rounded,
          required: false,
          complete: byKind('Final').isNotEmpty,
          emptyText: 'لا توجد صورة نهائية لهذا المكوّن. '
              'الصورة النهائية اختيارية.',
          images: byKind('Final'),
          suggestions: suggestionsByKind('Final'),
          suggestionKindLabel: 'صورة نهائية',
          onAdd: () => _addImages(
            product: product,
            component: component,
            kind: 'Final',
          ),
          onApprove: (suggestion) => _approveSuggestion(
            product: product,
            component: component,
            suggestion: suggestion,
            kindLabel: 'صورة نهائية',
          ),
        ),
      ],
    );
  }

  /// خانة معنونة واحدة: عنوانها وحالتها وصورها المعتمدة
  /// واقتراحات كتالوجها وزر «إضافة صور» واضح لها.
  Widget _slot(
    bool isDark, {
    required String title,
    required IconData icon,
    required bool required,
    required bool complete,
    required String emptyText,
    required List<Map<String, dynamic>> images,
    required List<Map<String, dynamic>> suggestions,
    required String suggestionKindLabel,
    required VoidCallback onAdd,
    required void Function(Map<String, dynamic> suggestion)? onApprove,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final pendingSuggestions =
        suggestions.where((s) => !mBool(s['approved'])).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(icon, size: 19, color: AppColors.classicGold(isDark)),
            Text(
              title,
              style: textTheme.titleSmall?.copyWith(
                color: AppColors.classicText(isDark),
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
            StatusBadge(
              label: required ? 'مطلوبة' : 'اختيارية',
              color: required
                  ? AppColors.classicWarning(isDark)
                  : AppColors.classicInfo(isDark),
              small: true,
            ),
            StatusBadge(
              label: complete
                  ? 'موجودة ومعتمدة'
                  : required
                      ? 'ناقصة'
                      : 'غير موجودة',
              color: complete
                  ? AppColors.classicSuccess(isDark)
                  : required
                      ? AppColors.classicError(isDark)
                      : AppColors.classicInfo(isDark),
              icon: complete
                  ? Icons.check_circle_rounded
                  : Icons.warning_amber_rounded,
              small: true,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (images.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Text(
              emptyText,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
          )
        else
          _tiles(
            isDark,
            images.map((image) => _imageTile(isDark, image)).toList(),
          ),
        if (pendingSuggestions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'اقتراحات الكتالوج — $suggestionKindLabel '
            '(لا تُحتسب مكتملة حتى يعتمدها المهندس)',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicText2(isDark),
              fontWeight: FontWeight.w800,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          _tiles(
            isDark,
            pendingSuggestions
                .map((suggestion) => _suggestionTile(
                      isDark,
                      suggestion,
                      suggestionKindLabel,
                      onApprove,
                    ))
                .toList(),
          ),
        ],
        if (_canEdit) ...[
          const SizedBox(height: 10),
          MActionButton(
            label: 'إضافة صور',
            icon: Icons.add_a_photo_rounded,
            color: AppColors.classicGold(isDark),
            busy: _busy,
            onTap: onAdd,
          ),
        ],
      ],
    );
  }

  /// بلاطات بصفتين على الشاشات الضيقة دون ارتفاعات محسوبة:
  /// كل بلاطة بارتفاع محتواها حتى لا يحدث overflow بخط كبير.
  Widget _tiles(bool isDark, List<Widget> tiles) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth > 560
            ? (constraints.maxWidth - 20) / 3
            : (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final tile in tiles) SizedBox(width: width, child: tile),
          ],
        );
      },
    );
  }

  Widget _imageTile(bool isDark, Map<String, dynamic> image) {
    final textTheme = Theme.of(context).textTheme;
    final url = JobOrderModuleService.imageUrl(image['url']);
    final sourceLabel = switch (mStr(image['source'])) {
      'catalog' => 'اقتراح كتالوج معتمد',
      'componentCatalog' => 'اقتراح كتالوج مكوّن معتمد',
      _ => 'مرفوعة للمعرض',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _imageBox(
          isDark,
          url,
          mStr(image['kindLabel'], 'صورة'),
          height: 140,
          onTap: url.isEmpty
              ? null
              : () => _openViewer(mStr(image['kindLabel'], 'صورة'), image),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            StatusBadge(
              label: mStr(image['kindLabel'], 'صورة'),
              color: AppColors.classicGold(isDark),
              small: true,
            ),
            StatusBadge(
              label: mBool(image['required']) ? 'مطلوبة' : 'اختيارية',
              color: mBool(image['required'])
                  ? AppColors.classicWarning(isDark)
                  : AppColors.classicInfo(isDark),
              small: true,
            ),
            StatusBadge(
              label: sourceLabel,
              color: AppColors.classicSuccess(isDark),
              icon: Icons.verified_rounded,
              small: true,
            ),
          ],
        ),
        if (mStr(image['dimensions']).isNotEmpty)
          _tileLine(isDark, 'المقاسات', mStr(image['dimensions'])),
        if (mStr(image['note']).isNotEmpty)
          _tileLine(isDark, 'ملاحظات', mStr(image['note'])),
        if (mStr(image['approvedBy']).isNotEmpty)
          _tileLine(
            isDark,
            'اعتمدها',
            [
              mStr(image['approvedBy']),
              if (mStr(image['approvedAt']).isNotEmpty)
                mDateTimeText(image['approvedAt']),
            ].join(' · '),
          ),
        if (_canEdit) ...[
          const SizedBox(height: 6),
          MActionButton(
            label: 'حذف من المعرض',
            icon: Icons.delete_outline_rounded,
            color: AppColors.classicError(isDark),
            busy: _busy,
            onTap: () => _deleteImage(image),
          ),
        ],
        if (url.isEmpty)
          Text(
            'ملف الصورة غير متاح من مصدره الحالي.',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.classicError(isDark),
              height: 1.5,
            ),
          ),
      ],
    );
  }

  Widget _suggestionTile(
    bool isDark,
    Map<String, dynamic> suggestion,
    String kindLabel,
    void Function(Map<String, dynamic> suggestion)? onApprove,
  ) {
    final url = JobOrderModuleService.imageUrl(suggestion['url']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _imageBox(
          isDark,
          url,
          kindLabel,
          height: 140,
          onTap: url.isEmpty
              ? null
              : () => _openViewer('اقتراح كتالوج — $kindLabel', {
                    'kindLabel': kindLabel,
                    'url': url,
                    'note': suggestion['note'],
                  }),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            StatusBadge(
              label: kindLabel,
              color: AppColors.classicGold(isDark),
              small: true,
            ),
            StatusBadge(
              label: 'اقتراح كتالوج',
              color: AppColors.classicInfo(isDark),
              icon: Icons.lightbulb_outline_rounded,
              small: true,
            ),
            if (mBool(suggestion['isPrimary']))
              StatusBadge(
                label: 'رئيسية في الكتالوج',
                color: AppColors.classicInfo(isDark),
                small: true,
              ),
          ],
        ),
        if (mStr(suggestion['note']).isNotEmpty)
          _tileLine(isDark, 'ملاحظة الكتالوج', mStr(suggestion['note'])),
        if (_canEdit && onApprove != null) ...[
          const SizedBox(height: 6),
          MActionButton(
            label: 'اعتماد الاقتراح',
            icon: Icons.verified_rounded,
            color: AppColors.classicSuccess(isDark),
            busy: _busy,
            onTap: () => onApprove(suggestion),
          ),
        ],
      ],
    );
  }

  Widget _tileLine(bool isDark, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        '$label: $value',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.classicText2(isDark),
              height: 1.55,
            ),
      ),
    );
  }

  Widget _imageBox(
    bool isDark,
    String url,
    String label, {
    required double height,
    VoidCallback? onTap,
  }) {
    final box = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        height: height,
        width: double.infinity,
        color: AppColors.classicInner(isDark),
        child: url.isEmpty
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.image_not_supported_rounded,
                    color: AppColors.classicHint(isDark),
                    size: 30,
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      'لا توجد صورة — $label',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.classicHint(isDark),
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                headers: JobOrderModuleService.imageHeaders,
                errorBuilder: (_, __, ___) => Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.broken_image_rounded,
                      color: AppColors.classicHint(isDark),
                      size: 30,
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'تعذر تحميل الصورة — $label',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.classicHint(isDark),
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
    if (onTap == null) return box;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: box,
    );
  }
}

class _AddChoice {
  final int productId;
  final int? componentId;
  final String kind;
  final String note;
  final String dimensions;
  final ImageSource source;

  const _AddChoice({
    required this.productId,
    required this.componentId,
    required this.kind,
    required this.note,
    required this.dimensions,
    required this.source,
  });
}

/// حوار «إضافة صور»: منتج أو مكوّن، نوع معنون مسموح لهدفه
/// فقط، مقاسات وملاحظات، ومصدر الصورة كاميرا أو معرض.
class _AddImageDialog extends StatefulWidget {
  final List<Map<String, dynamic>> products;
  final int? initialProductId;
  final int? initialComponentId;
  final String? initialKind;

  const _AddImageDialog({
    required this.products,
    this.initialProductId,
    this.initialComponentId,
    this.initialKind,
  });

  @override
  State<_AddImageDialog> createState() => _AddImageDialogState();
}

class _AddImageDialogState extends State<_AddImageDialog> {
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _dimensionsController = TextEditingController();
  int? _productId;
  int? _componentId;
  String _kind = 'ThreeD';
  ImageSource _source = ImageSource.gallery;

  static const Map<String, String> _kindLabels = {
    'Sample': 'عينة',
    'ThreeD': 'صورة 3D',
    'Drawing': 'رسم 2D',
    'Manufacturing': 'تصميم تصنيع',
    'Final': 'صورة نهائية',
  };

  List<String> get _kinds => _componentId == null
      ? const ['ThreeD', 'Sample', 'Final']
      : const ['Drawing', 'Manufacturing', 'Final'];

  Map<String, dynamic>? get _product {
    for (final product in widget.products) {
      if (mInt(product['productId']) == _productId) return product;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _productId = widget.initialProductId ??
        (widget.products.isEmpty
            ? null
            : mInt(widget.products.first['productId']));
    _componentId = widget.initialComponentId;
    final initialKind = widget.initialKind;
    if (initialKind != null && _kinds.contains(initialKind)) {
      _kind = initialKind;
    } else {
      _kind = _kinds.first;
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    _dimensionsController.dispose();
    super.dispose();
  }

  void _selectTarget(int? componentId) {
    setState(() {
      _componentId = componentId;
      if (!_kinds.contains(_kind)) _kind = _kinds.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final components = _product == null
        ? const <Map<String, dynamic>>[]
        : mList(_product!['components']);
    return IdentityDialog(
      icon: Icons.add_a_photo_rounded,
      title: 'إضافة صور',
      subtitle: 'صورة معنونة بنوعها ومقاساتها وملاحظاتها',
      actions: [
        IdentityDialogAction(
          label: 'إلغاء',
          onPressed: () => Navigator.pop(context),
        ),
        IdentityDialogAction(
          label: 'اختيار الصورة ورفعها',
          icon: Icons.upload_rounded,
          filled: true,
          onPressed: _productId == null
              ? null
              : () => Navigator.pop(
                    context,
                    _AddChoice(
                      productId: _productId!,
                      componentId: _componentId,
                      kind: _kind,
                      note: _noteController.text.trim(),
                      dimensions: _dimensionsController.text.trim(),
                      source: _source,
                    ),
                  ),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'لكل منتج صورة 3D واحدة مطلوبة، ولكل مكوّن رسم 2D '
              'وتصميم تصنيع مطلوبان. العينة والصورة النهائية '
              'اختياريتان، ولا توجد خانة مرجع إضافي.',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 14),
            _dropdown<int>(
              isDark,
              label: 'المنتج',
              value: _productId,
              items: [
                for (final product in widget.products)
                  DropdownMenuItem<int>(
                    value: mInt(product['productId']),
                    child: Text(
                      '${mStr(product['name'], 'منتج')} '
                      '(كود ${mStr(product['code'])})',
                    ),
                  ),
              ],
              onChanged: (value) => setState(() {
                _productId = value;
                _componentId = null;
                if (!_kinds.contains(_kind)) _kind = _kinds.first;
              }),
            ),
            const SizedBox(height: 12),
            _dropdown<int>(
              isDark,
              label: 'الصورة لمنتج أم مكوّن؟',
              value: _componentId ?? 0,
              items: [
                const DropdownMenuItem<int>(
                  value: 0,
                  child: Text('المنتج نفسه'),
                ),
                for (final component in components)
                  DropdownMenuItem<int>(
                    value: mInt(component['componentId']),
                    child: Text(
                      'مكوّن: ${mStr(component['name'], 'مكوّن')}',
                    ),
                  ),
              ],
              onChanged: (value) =>
                  _selectTarget(value == null || value == 0 ? null : value),
            ),
            const SizedBox(height: 12),
            _dropdown<String>(
              isDark,
              label: 'نوع الصورة',
              value: _kind,
              items: [
                for (final kind in _kinds)
                  DropdownMenuItem<String>(
                    value: kind,
                    child: Text(_kindLabels[kind] ?? kind),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _kind = value ?? _kinds.first),
            ),
            const SizedBox(height: 12),
            MTextField(
              label: 'المقاسات',
              controller: _dimensionsController,
              hint: 'مثال: 200 × 90 × 80 سم',
            ),
            const SizedBox(height: 12),
            MTextField(
              label: 'ملاحظات',
              controller: _noteController,
              hint: 'ملاحظة للتصنيع أو الاعتماد',
              maxLines: 3,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('من المعرض'),
                  avatar: const Icon(Icons.photo_library_rounded, size: 18),
                  selected: _source == ImageSource.gallery,
                  onSelected: (_) =>
                      setState(() => _source = ImageSource.gallery),
                ),
                ChoiceChip(
                  label: const Text('التقاط بالكاميرا'),
                  avatar: const Icon(Icons.photo_camera_rounded, size: 18),
                  selected: _source == ImageSource.camera,
                  onSelected: (_) =>
                      setState(() => _source = ImageSource.camera),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dropdown<T>(
    bool isDark, {
    required String label,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.bodyMedium?.copyWith(
            color: AppColors.classicText2(isDark),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<T>(
          // مفتاح بالقيمة حتى يعكس الحقل إعادة ضبط الهدف/النوع.
          key: ValueKey<String>('$label-$value'),
          initialValue: value,
          isExpanded: true,
          items: items,
          onChanged: onChanged,
          style: textTheme.bodyMedium?.copyWith(
            color: AppColors.classicText(isDark),
            fontSize: 14,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.classicInner(isDark),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }
}

/// حوار اعتماد اقتراح كتالوج بمقاسات وملاحظات اختيارية.
class _ApproveDialog extends StatefulWidget {
  final String title;
  final String subtitle;

  const _ApproveDialog({required this.title, required this.subtitle});

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _dimensionsController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    _dimensionsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IdentityDialog(
      icon: Icons.verified_rounded,
      title: widget.title,
      subtitle: widget.subtitle,
      actions: [
        IdentityDialogAction(
          label: 'إلغاء',
          onPressed: () => Navigator.pop(context),
        ),
        IdentityDialogAction(
          label: 'اعتماد الاقتراح',
          icon: Icons.verified_rounded,
          filled: true,
          onPressed: () => Navigator.pop(
            context,
            (_noteController.text.trim(), _dimensionsController.text.trim()),
          ),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'صورة الكتالوج اقتراح فقط حتى هذا الاعتماد؛ '
              'بعده تُحتسب معتمدة على هذا الجوب أوردر بعينه، '
              'ولا تتغير صورة الكتالوج الأصلية.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
            ),
            const SizedBox(height: 14),
            MTextField(
              label: 'المقاسات',
              controller: _dimensionsController,
              hint: 'مثال: 200 × 90 × 80 سم',
            ),
            const SizedBox(height: 12),
            MTextField(
              label: 'ملاحظات الاعتماد',
              controller: _noteController,
              maxLines: 3,
            ),
          ],
        ),
      ),
    );
  }
}

/// عرض صورة المعرض كاملة بالتكبير مع بياناتها كلها.
class _GalleryImageViewer extends StatelessWidget {
  final String title;
  final Map<String, dynamic> image;

  const _GalleryImageViewer({required this.title, required this.image});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final url = JobOrderModuleService.imageUrl(image['url']);
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(context, title: title),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: Container(
              color: AppColors.classicInner(isDark),
              constraints: const BoxConstraints(minHeight: 260),
              child: url.isEmpty
                  ? Icon(
                      Icons.broken_image_rounded,
                      size: 44,
                      color: AppColors.classicHint(isDark),
                    )
                  : InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4,
                      child: Image.network(
                        url,
                        fit: BoxFit.contain,
                        headers: JobOrderModuleService.imageHeaders,
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.broken_image_rounded,
                          size: 44,
                          color: AppColors.classicHint(isDark),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSectionHeader(
                  title: mStr(image['kindLabel'], title),
                  icon: Icons.photo_rounded,
                  accent: AppColors.classicGold(isDark),
                ),
                const SizedBox(height: 8),
                mInfoLine(context, isDark, 'المقاسات',
                    mStr(image['dimensions'])),
                mInfoLine(context, isDark, 'ملاحظات', mStr(image['note'])),
                mInfoLine(
                  context,
                  isDark,
                  'اعتمدها',
                  [
                    mStr(image['approvedBy']),
                    if (mStr(image['approvedAt']).isNotEmpty)
                      mDateTimeText(image['approvedAt']),
                  ].where((s) => s.isNotEmpty).join(' · '),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'أضافها',
                  [
                    mStr(image['createdBy']),
                    if (mStr(image['createdAt']).isNotEmpty)
                      mDateTimeText(image['createdAt']),
                  ].where((s) => s.isNotEmpty).join(' · '),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
