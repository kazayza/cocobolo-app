import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_order_module_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import '../manufacturing/manufacturing_common.dart';

/// معرض صور Job Order (بند بيومى 5) — مصدر صور الويب
/// الواحد: كل بند فاتورة على حدة (products[] لكل بند، ولا
/// تُدمج بنود المنتج الواحد) بخاناته من الخادم slots[]:
/// صورة 3D مطلوبة ومعرض إضافي اختياري متعدد للمنتج، ولكل
/// مكوّن رسم 2D وتصميم تصنيع مطلوبان وصورة نهائية
/// اختيارية، والمنتج بلا مكونات خاناته الثلاث على المنتج
/// نفسه. لا خانة عينة هنا؛ العينة على أمر التنفيذ كما هي.
///
/// الحالات من الخادم: Ready «جاهزة» وتكفي لاكتمال
/// المطلوب، Approved «معتمدة» اعتماد مدير أعلى لا شرط،
/// NotApplicable «لا ينطبق» وExceptionApproved «إعفاء
/// المدير» بالسبب، والناقص غياب الصورة فقط. صور الكتالوج
/// اقتراحات حتى تُتبنى على هذا البند بعينه. الأزرار
/// بأعلام الخادم لكل خانة وصورة فقط، وبعد موافقة العميل
/// الصور مجمدة فلا رفع ولا تبنّي ولا حذف ولا اعتماد.
class JobOrderGalleryScreen extends StatefulWidget {
  final int invoiceId;
  final int userId;
  final String username;

  /// منتج يُفتح وحده عند الدخول من زر «إضافة صور المنتج».
  final int? focusProductId;

  /// بند بعينه يُفتح وحده عند الدخول من مركز المراجعة.
  final int? focusDetailId;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const JobOrderGalleryScreen({
    super.key,
    required this.invoiceId,
    required this.userId,
    required this.username,
    this.focusProductId,
    this.focusDetailId,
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
  bool _missingOnly = false;
  int? _openDetailId;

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
  bool get _canAdd => _permissions.containsKey('canAdd')
      ? mBool(_permissions['canAdd'])
      : _canEdit;

  /// التفعيل والتجميد من الخادم كما هما؛ ready:false تعرض
  /// رسالة الخادم حرفيًا بلا اسم جدول أو سكربت.
  bool get _ready => _data['ready'] != false;
  bool get _frozen =>
      mBool(_data['frozen']) ||
      mBool(_permissions['frozen']) ||
      mBool(_summary['frozen']);

  /// هل لأي اقتراح في هذا البند أو مكوناته تبنٍّ مسموح
  /// بعلم الخادم canAdopt؟ به يظهر زر «تبنّي الكل» للبند.
  bool _productCanAdopt(Map<String, dynamic> product) {
    bool anyAdopt(List<Map<String, dynamic>> suggestions) =>
        suggestions.any((s) => mBool(s['canAdopt']) && !mBool(s['adopted']));
    if (anyAdopt(mList(product['suggestions']))) return true;
    return mList(product['components'])
        .any((c) => anyAdopt(mList(c['suggestions'])));
  }

  bool get _anyCanAdopt => _products.any(_productCanAdopt);
  List<String> get _help => ((_data['help'] as List?) ?? const [])
      .map(
        (line) => JobOrderModuleService.safeGalleryMessage(
          line,
          fallback: '',
        ),
      )
      .where((line) => line.trim().isNotEmpty)
      .toList();

  @override
  void initState() {
    super.initState();
    _openDetailId = widget.focusDetailId;
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _loading = false;
      if (_openDetailId == null && _products.isNotEmpty) {
        final missing = _products
            .where((p) => mInt(p['missingCount']) > 0)
            .toList();
        _openDetailId = mInt(
          (missing.isNotEmpty ? missing.first : _products.first)['detailId'],
        );
      }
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
        if (_openDetailId == null && _products.isNotEmpty) {
          // بند واحد مفتوح: المركّز عليه، وإلا أول بند به
          // نقص، وإلا أول بند — بمعرف البند لا المنتج حتى
          // لا تندمج بنود المنتج الواحد.
          final focused = _products.where(
            (p) => mInt(p['productId']) == widget.focusProductId,
          );
          final missing = _products
              .where((p) => mInt(p['missingCount']) > 0)
              .toList();
          _openDetailId = mInt(
            (focused.isNotEmpty
                ? focused.first
                : missing.isNotEmpty
                ? missing.first
                : _products.first)['detailId'],
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = JobOrderModuleService.friendlyGalleryError(
          e,
          fallback: 'تعذر تحميل معرض صور الجوب أوردر. حاول مرة أخرى.',
        );
        _loading = false;
      });
    }
  }

  Future<void> _run(
    Future<Map<String, dynamic>> Function() action, {
    bool refreshAfter = false,
  }) async {
    if (_busy || _isDebug) return;
    setState(() => _busy = true);
    try {
      final res = await action();
      if (!mounted) return;
      var message = JobOrderModuleService.safeGalleryMessage(
        res['message'],
        fallback: 'تم التسجيل.',
      );
      // تبنّي الكل: العدّان من الخادم في الرسالة نفسها.
      if (res.containsKey('adoptedCount')) {
        final adopted = mInt(res['adoptedCount']);
        final skipped = mInt(res['skippedCount']);
        message =
            'تُبنيت $adopted من مقترحات الكتالوج جاهزة'
            '${skipped > 0 ? '، وتُخطي $skipped (مكتملة أو بلا صلاحية)' : ''}.';
      }
      if (res['gallery'] is Map) {
        setState(() => _data = mMap(res['gallery']));
      }
      // بعد التبنّي نعيد جلب المعرض من الخادم دائمًا حتى
      // تظهر الصورة المتبناة في نفس الخانة وبحالتها الحقيقية
      // (جاهزة) ولا تبقى اقتراحًا أو حالة قديمة على الشاشة.
      // فشل التحديث لا يُبتلع ولا يمحو البيانات المعروضة.
      String? refreshError;
      if (refreshAfter) {
        try {
          final fresh = await _service.getGallery(widget.invoiceId);
          if (!mounted) return;
          setState(() => _data = fresh);
        } catch (e) {
          refreshError = JobOrderModuleService.friendlyGalleryError(
            e,
            fallback:
                'تم التبنّي لكن تعذر تحديث المعرض. حدّث الشاشة لعرض الحالة.',
          );
        }
      } else if (res['gallery'] is! Map) {
        await _load();
        if (!mounted) return;
      }
      if (!mounted) return;
      mSnack(context, refreshError ?? message, error: refreshError != null);
    } catch (e) {
      if (mounted) {
        mSnack(
          context,
          JobOrderModuleService.friendlyGalleryError(e),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// زر «إضافة صور»: اختيار البند أو المكوّن ونوع الصورة
  /// المعنون ومقاساتها وملاحظاتها منفصلين ومصدرها، ثم
  /// الرفع. الخانة التي ضُغط منها الزر تأتي مختارة
  /// مسبقًا، واستبدال صورة معرض إضافي بعينها بمعرفها.
  Future<void> _addImages({
    Map<String, dynamic>? product,
    Map<String, dynamic>? component,
    String? kind,
    int? replaceGalleryImageId,
  }) async {
    if (!_ready || _frozen || !_canAdd) return;
    final choice = await showDialog<_AddChoice>(
      context: context,
      builder: (_) => _AddImageDialog(
        products: _products,
        initialDetailId: product == null ? null : mInt(product['detailId']),
        initialComponentId: component == null
            ? null
            : mInt(component['componentId']),
        initialKind: kind,
      ),
    );
    if (choice == null || !mounted) return;
    // ضغط أطول ضلع إلى 2560 بكسل كحد أقصى قبل الرفع،
    // ورفض ما بقي فوق 5 ميغابايت بعد الضغط برسالة عربية.
    final picked = await ImagePicker().pickImage(
      source: choice.source,
      maxWidth: 2560,
      maxHeight: 2560,
      imageQuality: 88,
    );
    if (picked == null || !mounted) return;
    if (await picked.length() > 5 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الصورة أكبر من 5 ميغابايت بعد الضغط. اختر صورة أصغر أو قلّل جودتها ثم حاول مرة أخرى.')),
      );
      return;
    }
    await _run(
      () => _service.addGalleryImage(
        widget.invoiceId,
        detailId: choice.detailId,
        productId: choice.productId,
        componentId: choice.componentId,
        kind: choice.kind,
        filePath: picked.path,
        note: choice.note,
        dimensions: choice.dimensions,
        replaceGalleryImageId: replaceGalleryImageId,
      ),
    );
  }

  /// تبنّي كل مقترحات الكتالوج للأمر أو لبند واحد بعينه.
  Future<void> _adoptAll({Map<String, dynamic>? product}) async {
    if (!_ready || _frozen) return;
    await _run(
      () => _service.adoptAllCatalog(
        widget.invoiceId,
        detailId: product == null ? null : mInt(product['detailId']),
        productId: product == null ? null : mInt(product['productId']),
      ),
      refreshAfter: true,
    );
  }

  Future<String?> _reasonDialog(String title, String hint) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLines: 3,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(dialogContext, text);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _slotState({
    required Map<String, dynamic> product,
    Map<String, dynamic>? component,
    required String kind,
    required String state,
  }) async {
    final label = state == 'ExceptionApproved' ? 'إعفاء المدير' : 'لا ينطبق';
    final reason = await _reasonDialog(label, 'سبب «$label» (إلزامي)');
    if (reason == null || !mounted) return;
    await _run(
      () => _service.setGallerySlotState(
        widget.invoiceId,
        detailId: mInt(product['detailId']),
        productId: mInt(product['productId']),
        componentId: component == null ? null : mInt(component['componentId']),
        kind: kind,
        state: state,
        reason: reason,
      ),
    );
  }

  /// تبنّي اقتراح كتالوج على هذا البند بعينه بمقاسات
  /// وملاحظات منفصلين؛ الصورة المتبناة «جاهزة» وتكفي.
  Future<void> _adoptSuggestion({
    required Map<String, dynamic> product,
    Map<String, dynamic>? component,
    required Map<String, dynamic> suggestion,
    required String kindLabel,
    String? kind,
  }) async {
    if (!_ready || _frozen || !mBool(suggestion['canAdopt'])) return;
    // نوع الخانة الصريح بصيغته الكاملة: خانة العرض أولًا،
    // ثم نوع الاقتراح نفسه، واقتراح منتج بلا نوع هو Model3D.
    // بلا نوع معروف لا نرسل شيئًا حتى لا تقع الصورة في
    // خانة خاطئة أو يرفضها قيد الخادم برسالة خام.
    final effectiveKind = JobOrderModuleService.canonicalGalleryKind(
      kind ??
          suggestion['kind'] ??
          (component == null ? 'Model3D' : null),
    );
    final catalogImageId = mInt(suggestion['catalogImageId']);
    final componentImageId = mInt(suggestion['componentImageId']);
    if (effectiveKind == null ||
        (catalogImageId <= 0 && componentImageId <= 0) ||
        mInt(product['detailId']) <= 0 ||
        mInt(product['productId']) <= 0) {
      mSnack(
        context,
        'بيانات اقتراح الكتالوج أو خانته غير مكتملة. حدّث المعرض وحاول مرة أخرى.',
        error: true,
      );
      return;
    }
    final fields = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _AdoptDialog(
        title: 'تبنّي اقتراح الكتالوج — $kindLabel',
        subtitle: component == null
            ? mStr(product['name'], 'منتج')
            : '${mStr(product['name'])} — ${mStr(component['name'])}',
      ),
    );
    if (fields == null || !mounted) return;
    await _run(
      () => _service.adoptCatalogImage(
        widget.invoiceId,
        detailId: mInt(product['detailId']),
        productId: mInt(product['productId']),
        componentId: component == null ? null : mInt(component['componentId']),
        catalogImageId: catalogImageId > 0 ? catalogImageId : null,
        componentImageId: componentImageId > 0 ? componentImageId : null,
        note: fields.$1,
        dimensions: fields.$2,
        kind: effectiveKind,
      ),
      refreshAfter: true,
    );
  }

  Future<void> _deleteImage(Map<String, dynamic> image) async {
    final imageKind =
        JobOrderModuleService.canonicalGalleryKind(image['kind']) ?? '';
    final imageKindLabel = JobOrderModuleService.safeGalleryMessage(
      image['kindLabel'],
      fallback: _kindLabel(imageKind),
    );
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.delete_outline_rounded,
      title: 'حذف صورة المعرض',
      subtitle: imageKindLabel,
      message:
          'ستُحذف هذه الصورة من معرض هذا البند وتصبح '
          'مستبدلة بسجل حركة، وصور الكتالوج الأصلية كما هي. '
          'إن كانت مطلوبة ستعود ناقصة في العدّ وفي «مهامي». '
          'متابعة؟',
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
                title:
                    'معرض صور Job Order — '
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
              if (!_ready) ...[
                const SizedBox(height: 12),
                _noticeCard(
                  isDark,
                  icon: Icons.info_outline_rounded,
                  // رسالة الخادم كما هي حرفيًا، بلا اسم جدول
                  // أو سكربت.
                  text: JobOrderModuleService.safeGalleryMessage(
                    _data['message'],
                    fallback:
                        'معرض صور الجوب أوردر غير مفعّل بعد. '
                        'تواصل مع الإدارة لتفعيله.',
                  ),
                ),
              ],
              if (_frozen) ...[
                const SizedBox(height: 12),
                _noticeCard(
                  isDark,
                  icon: Icons.lock_rounded,
                  text:
                      'الصور مجمدة بعد موافقة العميل: لا رفع '
                      'ولا تبنّي ولا حذف ولا اعتماد ولا إعفاء '
                      'حتى طلب تعديل يعيد فتح المراجعة.',
                ),
              ],
              const SizedBox(height: 12),
              _helpCard(isDark),
              const SizedBox(height: 12),
              _summaryCard(isDark),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MChip(
                    label: 'الكل',
                    active: !_missingOnly,
                    onTap: () => setState(() => _missingOnly = false),
                  ),
                  MChip(
                    label: 'بها نقص',
                    active: _missingOnly,
                    icon: Icons.warning_amber_rounded,
                    onTap: () => setState(() => _missingOnly = true),
                  ),
                  if (_ready && !_frozen && _anyCanAdopt)
                    // تصغير الشريحة عند خط كبير بدل فيضها.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: MChip(
                        label: 'تبنّي كل مقترحات الكتالوج',
                        active: false,
                        icon: Icons.photo_library_rounded,
                        onTap: _busy ? () {} : () => _adoptAll(),
                      ),
                    ),
                ],
              ),
              if (_sample != null) ...[
                const SizedBox(height: 12),
                _sampleCard(isDark, _sample!),
              ],
              const SizedBox(height: 16),
              AppSectionHeader(
                title: 'بنود الجوب أوردر ومكوناتها',
                subtitle:
                    'كل بند على حدة، وكل صورة بعنوان '
                    'نوعها وحالتها ومقاساتها وملاحظاتها',
                icon: Icons.chair_rounded,
                accent: AppColors.classicGold(isDark),
              ),
              const SizedBox(height: 10),
              if (_products.isEmpty)
                const AppEmpty(
                  message: 'الفاتورة لا تحتوي على منتجات',
                  icon: Icons.chair_rounded,
                )
              else if (_missingOnly &&
                  _products.every((p) => mInt(p['missingCount']) == 0))
                const AppEmpty(
                  message: 'لا بنود بها نقص',
                  hint:
                      'كل الصور المطلوبة جاهزة أو معتمدة أو '
                      'لا ينطبق أو بإعفاء المدير',
                  icon: Icons.check_circle_rounded,
                )
              else
                for (final product in _products.where(
                  (p) => !_missingOnly || mInt(p['missingCount']) > 0,
                )) ...[
                  _productCard(isDark, product),
                  const SizedBox(height: 12),
                ],
              if (mList(_data['movements']).isNotEmpty) ...[
                const SizedBox(height: 4),
                _movementsCard(isDark),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// شريط تنبيه واضح: عدم التفعيل برسالة الخادم، أو
  /// تجميد الصور بعد موافقة العميل.
  Widget _noticeCard(
    bool isDark, {
    required IconData icon,
    required String text,
  }) {
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: AppColors.classicWarning(isDark)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.classicWarning(isDark),
                fontWeight: FontWeight.w800,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _movementsCard(bool isDark) {
    final movements = mList(_data['movements']);
    final limit = mInt(_data['movementsLimit']);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'سجل حركات الصور',
            subtitle:
                'آخر ${movements.length} حركة'
                '${limit > 0 ? ' من أحدث $limit مسجلة' : ''}، الأحدث أولًا',
            icon: Icons.history_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 8),
          for (final movement in movements) ...[
            Text(
              // الحركة ونوعها وحالتها كما يرسلها الخادم.
              [
                mStr(movement['actionLabel'], 'حركة صورة'),
                if (mStr(movement['kindLabel']).isNotEmpty)
                  mStr(movement['kindLabel']),
                if (mStr(movement['toStatus']).isNotEmpty)
                  'إلى ${_statusLabel(mStr(movement['toStatus']))}',
              ].join(': '),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700, height: 1.6),
            ),
            if (mStr(movement['note']).isNotEmpty)
              Text(
                mStr(movement['note']),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  height: 1.55,
                ),
              ),
            Text(
              '${mStr(movement['by'], 'غير مسجّل')} · '
              '${mDateTimeText(movement['at'])}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  /// تسمية حالة عربية من الخادم، والاحتياط خريطة الحالات
  /// الأربع المعروفة فقط.
  String _statusLabel(String status) => switch (status) {
    'Ready' => 'جاهزة',
    'Approved' => 'معتمدة',
    'NotApplicable' => 'لا ينطبق',
    'ExceptionApproved' => 'إعفاء المدير',
    'Superseded' => 'مستبدلة',
    _ => 'حالة غير معروفة',
  };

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
          if (_ready && !_frozen && _canAdd)
            MActionButton(
              label: 'إضافة صور',
              icon: Icons.add_a_photo_rounded,
              color: AppColors.classicGold(isDark),
              busy: _busy,
              onTap: () => _addImages(),
            )
          else if (_frozen)
            Text(
              'الصور مجمدة بعد موافقة العميل، فلا إضافة ولا '
              'تبنّي حتى طلب تعديل يعيد فتح المراجعة.',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicWarning(isDark),
                fontWeight: FontWeight.w700,
                height: 1.6,
              ),
            )
          else if (_ready)
            Text(
              'العرض فقط لحسابك. الإضافة والتبنّي للمهندسين '
              'المسندين ومديري المصنع والإنتاج والأدمن: '
              'مهندس التصميم '
              '(${mStr(_people['designName'], 'لم يُستلم')}) '
              'ومهندس التنفيذ '
              '(${mStr(_people['executionName'], 'لم يُستلم')})، '
              'واعتماد الصورة الجاهزة للمديرين والأدمن فقط.',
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
                ? 'كل المطلوب مكتمل: جاهز أو معتمد أو لا '
                      'ينطبق أو بإعفاء المدير'
                : 'الناقص غياب الصورة فقط، ويظهر في «مهامي» '
                      'للمهندسين حتى يكتمل',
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
          mInfoLine(
            context,
            isDark,
            'مهندس التصميم',
            mStr(_people['designName'], 'لم يُستلم'),
          ),
          mInfoLine(
            context,
            isDark,
            'مهندس التنفيذ',
            mStr(_people['executionName'], 'لم يُستلم'),
          ),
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

  /// عينة أمر التنفيذ معنونة «عينة» كما هي خارج المعرض؛
  /// لا خانة عينة في خانات البنود إطلاقًا.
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
          mInfoLine(
            context,
            isDark,
            'المسؤول',
            mStr(sample['responsibleName']),
          ),
          if (mStr(sample['dueAt']).isNotEmpty)
            mInfoLine(
              context,
              isDark,
              'موعد الاعتماد',
              mDateTimeText(sample['dueAt']),
            ),
          if (mStr(sample['deliveredAt']).isNotEmpty)
            mInfoLine(
              context,
              isDark,
              'سُلّمت في',
              mDateTimeText(sample['deliveredAt']),
            ),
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

  /// بطاقة بند واحد بعينه: خاناته من slots[] كما يرسلها
  /// الخادم، وعدّ ناقصه منه لا محسوبًا محليًا.
  Widget _productCard(bool isDark, Map<String, dynamic> product) {
    final textTheme = Theme.of(context).textTheme;
    final missing = mInt(product['missingCount']);
    final detailId = mInt(product['detailId']);
    final open = _openDetailId == detailId;
    final slots = mList(product['slots']);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _openDetailId = open ? null : detailId),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: AppSectionHeader(
              title: mStr(product['name'], 'منتج'),
              subtitle:
                  'كود ${mStr(product['code'])} · '
                  'الكمية ${mStr(product['quantityText'])} · '
                  'بند $detailId'
                  '${open ? '' : ' · اضغط لفتح البند'}',
              icon: Icons.chair_rounded,
              accent: AppColors.classicGold(isDark),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatusBadge(
                    label: missing == 0 ? 'مكتمل' : 'ناقص $missing',
                    color: missing == 0
                        ? AppColors.classicSuccess(isDark)
                        : AppColors.classicError(isDark),
                    small: true,
                  ),
                  Icon(
                    open
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.classicText2(isDark),
                  ),
                ],
              ),
            ),
          ),
          if (!open)
            const SizedBox.shrink()
          else ...[
            const SizedBox(height: 8),
            if (_ready && !_frozen && _productCanAdopt(product)) ...[
              MActionButton(
                label: 'تبنّي كل مقترحات الكتالوج لهذا البند',
                icon: Icons.photo_library_rounded,
                color: AppColors.classicSuccess(isDark),
                busy: _busy,
                onTap: () => _adoptAll(product: product),
              ),
              const SizedBox(height: 10),
            ],
            mInfoLine(context, isDark, 'المقاس', mStr(product['size'])),
            mInfoLine(context, isDark, 'المتغيرات', mStr(product['variables'])),
            mInfoLine(
              context,
              isDark,
              'الاستبعادات',
              mStr(product['exclusions']),
            ),
            mInfoLine(context, isDark, 'الوصف', mStr(product['description'])),
            mInfoLine(
              context,
              isDark,
              'ملاحظات التصنيع',
              mStr(product['manufacturingDescription']),
            ),
            if ((product['missingLabels'] as List?)?.isNotEmpty == true)
              mInfoLine(
                context,
                isDark,
                'ناقص البند نفسه',
                (product['missingLabels'] as List).join('، '),
                strong: true,
              ),
            // خانات البند من الخادم: منتج بمكونات صورة 3D
            // ومعرض إضافي، وبلا مكونات تزيد رسم 2D وتصميم
            // تصنيع وصورة نهائية على المنتج نفسه.
            for (final slot in slots) ...[
              const SizedBox(height: 14),
              _slot(
                isDark,
                product: product,
                slot: slot,
                suggestions:
                    JobOrderModuleService.canonicalGalleryKind(
                          slot['kind'],
                        ) ==
                        'Model3D'
                    ? mList(product['suggestions'])
                          .where(
                            (suggestion) =>
                                JobOrderModuleService.canonicalGalleryKind(
                                  suggestion['kind'] ?? 'Model3D',
                                ) ==
                                'Model3D',
                          )
                          .toList()
                    : const [],
              ),
            ],
            for (final component in mList(product['components'])) ...[
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              _componentSection(isDark, product, component, textTheme),
            ],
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
    final suggestions = mList(component['suggestions']);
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
        mInfoLine(
          context,
          isDark,
          'الاستبعادات',
          mStr(component['exclusions']),
        ),
        mInfoLine(
          context,
          isDark,
          'المنتج المرتبط',
          mStr(component['linkedProductName']),
        ),
        mInfoLine(
          context,
          isDark,
          'ملاحظة المواصفات',
          mStr(component['specNote']),
        ),
        if ((component['missingLabels'] as List?)?.isNotEmpty == true)
          mInfoLine(
            context,
            isDark,
            'ناقص المكوّن',
            (component['missingLabels'] as List).join('، '),
            strong: true,
          ),
        // خانات المكوّن من الخادم: رسم 2D وتصميم تصنيع
        // مطلوبان وصورة نهائية اختيارية.
        for (final slot in mList(component['slots'])) ...[
          const SizedBox(height: 14),
          _slot(
            isDark,
            product: product,
            component: component,
            slot: slot,
            suggestions: suggestions
                .where(
                  (s) =>
                      JobOrderModuleService.canonicalGalleryKind(
                        s['kind'],
                      ) ==
                      JobOrderModuleService.canonicalGalleryKind(
                        slot['kind'],
                      ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }

  String _kindLabel(String kind) => switch (kind) {
    'Model3D' => 'صورة 3D',
    'Gallery' => 'معرض إضافي',
    'Drawing' => 'رسم 2D',
    'Manufacturing' => 'تصميم تصنيع',
    'Final' => 'صورة نهائية',
    _ => 'صورة',
  };

  IconData _kindIcon(String kind) => switch (kind) {
    'Model3D' => Icons.view_in_ar_rounded,
    'Gallery' => Icons.photo_library_rounded,
    'Drawing' => Icons.architecture_rounded,
    'Manufacturing' => Icons.precision_manufacturing_rounded,
    _ => Icons.photo_rounded,
  };

  /// خانة واحدة من slots[] الخادم: عنوانها وحالتها كما هي
  /// وصورها واقتراحات كتالوجها وأزرارها بأعلام الخادم
  /// فقط. Ready «جاهزة» مكتملة، والناقص غياب الصورة.
  Widget _slot(
    bool isDark, {
    required Map<String, dynamic> product,
    Map<String, dynamic>? component,
    required Map<String, dynamic> slot,
    required List<Map<String, dynamic>> suggestions,
  }) {
    final textTheme = Theme.of(context).textTheme;
    // النوع بصيغته الكاملة دائمًا حتى لو رجع باسم قديم،
    // فتظهر الصورة المتبناة وتُرسل كتاباتها لنفس الخانة.
    final kind =
        JobOrderModuleService.canonicalGalleryKind(slot['kind']) ??
        mStr(slot['kind']);
    final serverKindLabel = mStr(slot['kindLabel']);
    final title = serverKindLabel.isNotEmpty &&
            RegExp(r'[\u0600-\u06FF]').hasMatch(serverKindLabel)
        ? serverKindLabel
        : _kindLabel(kind);
    final required = mBool(slot['required']);
    final images = mList(slot['images']);
    // حالة الخانة من صورتها الحية إن غابت عن الخانة،
    // والاكتمال يتبع الحالة الحقيقية لا علمًا متأخرًا:
    // المتبناة Ready تظهر «جاهزة» ومكتملة في نفس الخانة.
    final status = mStr(slot['status']).isNotEmpty
        ? mStr(slot['status'])
        : (images.isEmpty ? '' : mStr(images.first['status']));
    final complete =
        mBool(slot['complete']) ||
        const {
          'Ready',
          'Approved',
          'NotApplicable',
          'ExceptionApproved',
        }.contains(status) ||
        images.any(
          (image) => const {
            'Ready',
            'Approved',
          }.contains(mStr(image['status'])),
        );
    final isGallery = kind == 'Gallery';
    // الاقتراح الذي صار صورة في هذه الخانة لا يبقى معروضًا
    // اقتراحًا حتى لو تأخر علم adopted من الخادم.
    final adoptedIds = <int>{
      for (final image in images) ...[
        mInt(image['catalogImageId']),
        mInt(image['componentImageId']),
        mInt(image['sourceRefId']),
      ],
    }..removeWhere((id) => id <= 0);
    final pendingSuggestions = suggestions
        .where(
          (s) =>
              !mBool(s['adopted']) &&
              !adoptedIds.contains(mInt(s['catalogImageId'])) &&
              !adoptedIds.contains(mInt(s['componentImageId'])),
        )
        .toList();
    final slotStateId = slot['slotStateId'];
    final canEdit = _ready && !_frozen && mBool(slot['canEdit']);
    final canNotApplicable =
        _ready && !_frozen && mBool(slot['canNotApplicable']);
    final canException = _ready && !_frozen && mBool(slot['canException']);
    // شارة الحالة من الخادم: لا ينطبق/إعفاء بالسبب، أو
    // جاهزة/معتمدة، أو ناقصة عند الغياب فقط.
    final (badgeLabel, badgeColor, badgeIcon) = switch ((
      status,
      required,
      complete,
    )) {
      ('NotApplicable', _, _) => (
        'لا ينطبق',
        AppColors.classicWarning(isDark),
        Icons.block_rounded,
      ),
      ('ExceptionApproved', _, _) => (
        'إعفاء المدير',
        AppColors.classicInfo(isDark),
        Icons.shield_rounded,
      ),
      (_, _, true) when isGallery => (
        '${images.length} صورة في المعرض الإضافي',
        AppColors.classicSuccess(isDark),
        Icons.check_circle_rounded,
      ),
      (_, _, true) => (
        JobOrderModuleService.safeGalleryMessage(
          slot['statusLabel'],
          fallback: _statusLabel(status),
        ),
        AppColors.classicSuccess(isDark),
        Icons.check_circle_rounded,
      ),
      (_, true, _) => (
        'ناقصة',
        AppColors.classicError(isDark),
        Icons.warning_amber_rounded,
      ),
      _ => (
        'غير موجودة — اختيارية',
        AppColors.classicInfo(isDark),
        Icons.info_outline_rounded,
      ),
    };
    final emptyText = switch (kind) {
      'Model3D' =>
        'لا توجد صورة 3D لهذا البند بعد. تبنَّ '
            'اقتراحًا من الكتالوج أو ارفع صورة 3D جديدة، '
            'والجاهزة تكفي لاكتمال المطلوب.',
      'Gallery' =>
        'لا صور في المعرض الإضافي لهذا البند. '
            'المعرض الإضافي اختياري ومتعدد الصور.',
      'Drawing' =>
        'لا يوجد رسم 2D بعد. تبنَّ اقتراح '
            'الكتالوج أو ارفع رسمًا جديدًا بمقاساته.',
      'Manufacturing' =>
        'لا يوجد تصميم تصنيع بعد. تبنَّ '
            'اقتراح الكتالوج أو ارفع تصميمًا جديدًا بملاحظاته.',
      _ => 'لا توجد صورة نهائية. الصورة النهائية اختيارية.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(
              _kindIcon(kind),
              size: 19,
              color: AppColors.classicGold(isDark),
            ),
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
              label: badgeLabel,
              color: badgeColor,
              icon: badgeIcon,
              small: true,
            ),
            if (_frozen)
              StatusBadge(
                label: 'مجمدة بعد موافقة العميل',
                color: AppColors.classicWarning(isDark),
                icon: Icons.lock_rounded,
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
            images
                .map(
                  (image) => _imageTile(
                    isDark,
                    image,
                    product: product,
                    component: component,
                  ),
                )
                .toList(),
          ),
        if (pendingSuggestions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'اقتراحات الكتالوج — $title '
            '(لا تُحتسب مكتملة حتى تُتبنى على هذا البند)',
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
                .map(
                  (suggestion) => _suggestionTile(
                    isDark,
                    suggestion,
                    title,
                    product: product,
                    component: component,
                    slotKind: kind,
                  ),
                )
                .toList(),
          ),
        ],
        if (slotStateId != null) ...[
          const SizedBox(height: 8),
          Text(
            '${JobOrderModuleService.safeGalleryMessage(slot['statusLabel'], fallback: _statusLabel(status))}: '
            '${JobOrderModuleService.safeGalleryMessage(slot['reason'], fallback: '')}',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicWarning(isDark),
              fontWeight: FontWeight.w700,
              height: 1.6,
            ),
          ),
        ],
        // أزرار الخانة بأعلام الخادم فقط؛ التجميد أو عدم
        // التفعيل يخفيها كلها فلا أزرار ميتة.
        if (canEdit || canNotApplicable || canException) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canEdit && (isGallery || images.isEmpty))
                SizedBox(
                  width: 210,
                  child: MActionButton(
                    label: isGallery ? 'إضافة صورة للمعرض الإضافي' : 'رفع صورة',
                    icon: Icons.add_a_photo_rounded,
                    color: AppColors.classicGold(isDark),
                    busy: _busy,
                    onTap: () => _addImages(
                      product: product,
                      component: component,
                      kind: kind,
                    ),
                  ),
                ),
              if (canNotApplicable && status != 'NotApplicable')
                SizedBox(
                  width: 190,
                  child: MActionButton(
                    label: 'لا ينطبق',
                    icon: Icons.block_rounded,
                    color: AppColors.classicWarning(isDark),
                    busy: _busy,
                    onTap: () => _slotState(
                      product: product,
                      component: component,
                      kind: kind,
                      state: 'NotApplicable',
                    ),
                  ),
                ),
              if (canException && status != 'ExceptionApproved')
                SizedBox(
                  width: 190,
                  child: MActionButton(
                    label: 'إعفاء المدير',
                    icon: Icons.verified_user_rounded,
                    color: AppColors.classicInfo(isDark),
                    busy: _busy,
                    onTap: () => _slotState(
                      product: product,
                      component: component,
                      kind: kind,
                      state: 'ExceptionApproved',
                    ),
                  ),
                ),
              // إلغاء الحالة: الإعفاء للمديرين (canException)
              // و«لا ينطبق» لمن يحرر الخانة (canEdit).
              if (slotStateId != null &&
                  ((status == 'ExceptionApproved' && canException) ||
                      (status == 'NotApplicable' && canEdit)))
                SizedBox(
                  width: 190,
                  child: MActionButton(
                    label: 'إلغاء الحالة',
                    icon: Icons.undo_rounded,
                    color: AppColors.classicError(isDark),
                    busy: _busy,
                    onTap: () => _run(
                      () => _service.clearGallerySlotState(
                        widget.invoiceId,
                        mInt(slotStateId),
                      ),
                    ),
                  ),
                ),
            ],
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

  Widget _imageTile(
    bool isDark,
    Map<String, dynamic> image, {
    required Map<String, dynamic> product,
    Map<String, dynamic>? component,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final url = JobOrderModuleService.imageUrl(image['url']);
    final status = mStr(image['status']);
    final imageKind =
        JobOrderModuleService.canonicalGalleryKind(image['kind']) ?? '';
    final imageKindLabel = JobOrderModuleService.safeGalleryMessage(
      image['kindLabel'],
      fallback: _kindLabel(imageKind),
    );
    final sourceLabel = switch (mStr(image['source'])) {
      'catalog' => 'متبناة من كتالوج المنتج',
      'componentCatalog' => 'متبناة من كتالوج المكوّن',
      _ => 'مرفوعة للمعرض',
    };
    final canEdit = _ready && !_frozen && mBool(image['canEdit']);
    // اعتماد الصورة للمديرين/الأدمن فقط بعلم الخادم،
    // ولا يظهر للمهندس؛ الجاهزة مكتملة بلا اعتماد.
    final canApprove = _ready && !_frozen && mBool(image['canApprove']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _imageBox(
          isDark,
          url,
          imageKindLabel,
          height: 140,
          onTap: url.isEmpty
              ? null
              : () => _openViewer(imageKindLabel, image),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            StatusBadge(
              label: imageKindLabel,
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
              label: JobOrderModuleService.safeGalleryMessage(
                image['statusLabel'],
                fallback: _statusLabel(status),
              ),
              color: status == 'Approved'
                  ? AppColors.classicSuccess(isDark)
                  : AppColors.classicInfo(isDark),
              icon: status == 'Approved'
                  ? Icons.verified_rounded
                  : Icons.check_circle_rounded,
              small: true,
            ),
            StatusBadge(
              label: sourceLabel,
              color: AppColors.classicText2(isDark),
              small: true,
            ),
            if (_frozen || mBool(image['frozen']))
              StatusBadge(
                label: 'مجمدة',
                color: AppColors.classicWarning(isDark),
                icon: Icons.lock_rounded,
                small: true,
              ),
          ],
        ),
        // المقاسات والملاحظات منفصلتان كما يرجعان من الخادم.
        if (mStr(image['dimensions']).isNotEmpty)
          _tileLine(isDark, 'المقاسات', mStr(image['dimensions'])),
        if (mStr(image['note']).isNotEmpty)
          _tileLine(isDark, 'ملاحظات', mStr(image['note'])),
        if (mStr(image['uploadedBy']).isNotEmpty)
          _tileLine(
            isDark,
            'أضافها',
            [
              mStr(image['uploadedBy']),
              if (mStr(image['uploadedAt']).isNotEmpty)
                mDateTimeText(image['uploadedAt']),
            ].join(' · '),
          ),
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
        if (canApprove) ...[
          const SizedBox(height: 6),
          MActionButton(
            label: 'اعتماد الصورة',
            icon: Icons.verified_rounded,
            color: AppColors.classicSuccess(isDark),
            busy: _busy,
            onTap: () => _run(
              () => _service.approveGalleryImage(
                widget.invoiceId,
                mInt(image['galleryImageId']),
              ),
            ),
          ),
        ],
        if (canEdit) ...[
          const SizedBox(height: 6),
          MActionButton(
            // استبدال هذه الصورة بعينها؛ المعرض الإضافي
            // بمعرفها حتى لا تُستبدل صورة أخرى منه.
            label: 'استبدال هذه الصورة',
            icon: Icons.find_replace_rounded,
            color: AppColors.classicGold(isDark),
            busy: _busy,
            onTap: () => _addImages(
              product: product,
              component: component,
              kind: imageKind,
              replaceGalleryImageId: imageKind == 'Gallery'
                  ? mInt(image['galleryImageId'])
                  : null,
            ),
          ),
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
    String kindLabel, {
    required Map<String, dynamic> product,
    Map<String, dynamic>? component,
    String? slotKind,
  }) {
    final url = JobOrderModuleService.imageUrl(suggestion['url']);
    final canAdopt = _ready && !_frozen && mBool(suggestion['canAdopt']);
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
        if (canAdopt) ...[
          const SizedBox(height: 6),
          MActionButton(
            label: slotKind == 'Model3D' ? 'تبنّي كصورة 3D' : 'تبنّي الاقتراح',
            icon: Icons.photo_library_rounded,
            color: AppColors.classicSuccess(isDark),
            busy: _busy,
            onTap: () => _adoptSuggestion(
              product: product,
              component: component,
              suggestion: suggestion,
              kindLabel: kindLabel,
              kind: slotKind,
            ),
          ),
          // اقتراح منتج يمكن تبنّيه أيضًا في المعرض
          // الإضافي الاختياري بدل خانة 3D.
          if (component == null && slotKind == 'Model3D') ...[
            const SizedBox(height: 6),
            MActionButton(
              label: 'تبنّي في المعرض الإضافي',
              icon: Icons.photo_library_rounded,
              color: AppColors.classicInfo(isDark),
              busy: _busy,
              onTap: () => _adoptSuggestion(
                product: product,
                component: component,
                suggestion: suggestion,
                kindLabel: 'معرض إضافي',
                kind: 'Gallery',
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _tileLine(bool isDark, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        '$label: $value',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.classicText2(isDark), height: 1.55),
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
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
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
                ),
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                headers: JobOrderModuleService.imageHeaders,
                errorBuilder: (_, __, ___) => FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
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
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: AppColors.classicHint(isDark),
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ),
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
  final int detailId;
  final int productId;
  final int? componentId;
  final String kind;
  final String note;
  final String dimensions;
  final ImageSource source;

  const _AddChoice({
    required this.detailId,
    required this.productId,
    required this.componentId,
    required this.kind,
    required this.note,
    required this.dimensions,
    required this.source,
  });
}

/// حوار «إضافة صور»: بند بعينه أو مكوّنه، نوع معنون من
/// خانات الخادم لهدفه فقط (لا عينة هنا)، مقاسات وملاحظات
/// منفصلتان، ومصدر الصورة كاميرا أو معرض.
class _AddImageDialog extends StatefulWidget {
  final List<Map<String, dynamic>> products;
  final int? initialDetailId;
  final int? initialComponentId;
  final String? initialKind;

  const _AddImageDialog({
    required this.products,
    this.initialDetailId,
    this.initialComponentId,
    this.initialKind,
  });

  @override
  State<_AddImageDialog> createState() => _AddImageDialogState();
}

class _AddImageDialogState extends State<_AddImageDialog> {
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _dimensionsController = TextEditingController();
  int? _detailId;
  int? _componentId;
  String _kind = 'Model3D';
  ImageSource _source = ImageSource.gallery;

  static const Map<String, String> _kindLabels = {
    'Model3D': 'صورة 3D',
    'Gallery': 'معرض إضافي',
    'Drawing': 'رسم 2D',
    'Manufacturing': 'تصميم تصنيع',
    'Final': 'صورة نهائية',
  };

  Map<String, dynamic>? get _product {
    for (final product in widget.products) {
      if (mInt(product['detailId']) == _detailId) return product;
    }
    return null;
  }

  Map<String, dynamic>? get _component {
    final product = _product;
    if (product == null || _componentId == null) return null;
    for (final component in mList(product['components'])) {
      if (mInt(component['componentId']) == _componentId) {
        return component;
      }
    }
    return null;
  }

  /// الأنواع المسموحة من خانات الخادم للهدف المختار نفسه،
  /// فلا عينة ولا نوع على هدف لا يقبله.
  List<String> get _kinds {
    final slots = _component != null
        ? mList(_component!['slots'])
        : _product == null
        ? const <Map<String, dynamic>>[]
        : mList(_product!['slots']);
    final kinds = <String>[];
    for (final slot in slots) {
      final kind = JobOrderModuleService.canonicalGalleryKind(slot['kind']);
      if (kind != null && !kinds.contains(kind)) kinds.add(kind);
    }
    return kinds.isEmpty ? const ['Model3D'] : kinds;
  }

  @override
  void initState() {
    super.initState();
    _detailId =
        widget.initialDetailId ??
        (widget.products.isEmpty
            ? null
            : mInt(widget.products.first['detailId']));
    _componentId = widget.initialComponentId;
    final initialKind = JobOrderModuleService.canonicalGalleryKind(
      widget.initialKind,
    );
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
          onPressed: _detailId == null || _product == null
              ? null
              : () => Navigator.pop(
                  context,
                  _AddChoice(
                    detailId: _detailId!,
                    productId: mInt(_product!['productId']),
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
              'لكل بند صورة 3D مطلوبة ومعرض إضافي اختياري '
              'متعدد، ولكل مكوّن رسم 2D وتصميم تصنيع '
              'مطلوبان وصورة نهائية اختيارية، والمنتج بلا '
              'مكونات خاناته على المنتج نفسه. لا خانة عينة '
              'هنا؛ العينة على أمر التنفيذ.',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 14),
            _dropdown<int>(
              isDark,
              label: 'البند',
              value: _detailId,
              items: [
                for (final product in widget.products)
                  DropdownMenuItem<int>(
                    value: mInt(product['detailId']),
                    child: Text(
                      '${mStr(product['name'], 'منتج')} '
                      '(كود ${mStr(product['code'])} · '
                      'كمية ${mStr(product['quantityText'])} · '
                      'بند ${mInt(product['detailId'])})',
                    ),
                  ),
              ],
              onChanged: (value) => setState(() {
                _detailId = value;
                _componentId = null;
                if (!_kinds.contains(_kind)) _kind = _kinds.first;
              }),
            ),
            const SizedBox(height: 12),
            _dropdown<int>(
              isDark,
              label: 'الصورة للبند أم لمكوّن؟',
              value: _componentId ?? 0,
              items: [
                const DropdownMenuItem<int>(
                  value: 0,
                  child: Text('البند نفسه'),
                ),
                for (final component in components)
                  DropdownMenuItem<int>(
                    value: mInt(component['componentId']),
                    child: Text('مكوّن: ${mStr(component['name'], 'مكوّن')}'),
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
                    child: Text(_kindLabels[kind] ?? 'صورة'),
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
              hint: 'ملاحظة للتصنيع',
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
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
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

/// حوار تبنّي اقتراح كتالوج بمقاسات وملاحظات اختيارية
/// منفصلتين؛ المتبناة «جاهزة» وتكفي لاكتمال المطلوب.
class _AdoptDialog extends StatefulWidget {
  final String title;
  final String subtitle;

  const _AdoptDialog({required this.title, required this.subtitle});

  @override
  State<_AdoptDialog> createState() => _AdoptDialogState();
}

class _AdoptDialogState extends State<_AdoptDialog> {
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
          label: 'تبنّي الاقتراح',
          icon: Icons.verified_rounded,
          filled: true,
          onPressed: () => Navigator.pop(context, (
            _noteController.text.trim(),
            _dimensionsController.text.trim(),
          )),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'صورة الكتالوج اقتراح فقط حتى هذا التبنّي؛ '
              'بعده تُنسخ جاهزة على هذا البند بعينه وتكفي '
              'لاكتمال المطلوب، ولا تتغير صورة الكتالوج '
              'الأصلية. اعتماد المدير مستوى أعلى لا شرط.',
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
              label: 'ملاحظات',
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
                mInfoLine(
                  context,
                  isDark,
                  'الحالة',
                  mStr(image['statusLabel']),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'المقاسات',
                  mStr(image['dimensions']),
                ),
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
                    mStr(image['uploadedBy'], mStr(image['createdBy'])),
                    if (mStr(image['uploadedAt']).isNotEmpty)
                      mDateTimeText(image['uploadedAt'])
                    else if (mStr(image['createdAt']).isNotEmpty)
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
