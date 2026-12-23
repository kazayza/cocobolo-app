import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/manufacturing_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'manufacturing_common.dart';

/// صور المرحلة بخاناتها — خانة لكل مكوّن أو قطعة داخل المنتج،
/// والرفع والحذف لمسؤول المرحلة نفسه والأدمن (canManage من
/// الخادم). العرض كامل الشاشة بالتكبير، والرفع من الكاميرا أو
/// المعرض إلى خانة من خانات المنتج ومكوناته.
class StageImagesScreen extends StatefulWidget {
  final int stageId;
  final String stageName;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const StageImagesScreen({
    super.key,
    required this.stageId,
    required this.stageName,
    this.debugSnapshot,
  });

  @override
  State<StageImagesScreen> createState() => _StageImagesScreenState();
}

class _StageImagesScreenState extends State<StageImagesScreen> {
  final ManufacturingService _service = ManufacturingService();

  bool _canManage = false;
  List<Map<String, dynamic>> _slots = [];
  bool _loading = true;
  String? _error;
  bool _changed = false;
  bool _uploading = false;
  final Set<int> _deletingIds = {};

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  int get _totalImages =>
      _slots.fold(0, (sum, slot) => sum + mList(slot['images']).length);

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

  void _apply(Map<String, dynamic> data) {
    _canManage = mBool(data['canManage']);
    _slots = mList(data['slots']);
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getStageImages(widget.stageId);
      if (!mounted) return;
      setState(() {
        _apply(data);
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

  Future<void> _upload() async {
    if (_uploading || _isDebug) return;
    final slot = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _SlotPickerDialog(slots: _slots),
    );
    if (slot == null || !mounted) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.classicCard(_isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              minTileHeight: 56,
              leading: Icon(
                Icons.photo_camera_rounded,
                color: AppColors.classicGold(_isDark),
              ),
              title: Text(
                'التقاط صورة',
                style: Theme.of(ctx).textTheme.bodyLarge?.copyWith(
                      color: AppColors.classicText(_isDark),
                      fontWeight: FontWeight.w700,
                    ),
              ),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              minTileHeight: 56,
              leading: Icon(
                Icons.photo_library_rounded,
                color: AppColors.classicGold(_isDark),
              ),
              title: Text(
                'اختيار من المعرض',
                style: Theme.of(ctx).textTheme.bodyLarge?.copyWith(
                      color: AppColors.classicText(_isDark),
                      fontWeight: FontWeight.w700,
                    ),
              ),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final res = await _service.uploadStageImage(
        widget.stageId,
        filePath: picked.path,
        slotKey: slot.$1,
        slotName: slot.$2,
      );
      _changed = true;
      if (mounted) {
        mSnack(context, mStr(res['message'], 'تم إرفاق صورة المرحلة'));
      }
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> image) async {
    final imageId = mInt(image['imageId']);
    if (imageId <= 0 || _deletingIds.contains(imageId)) return;
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.delete_outline_rounded,
      title: 'حذف صورة المرحلة',
      subtitle: widget.stageName,
      message: 'سيتم حذف هذه الصورة نهائيًا من خانة المرحلة. متابعة؟',
      confirmLabel: 'حذف',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _deletingIds.add(imageId));
    try {
      final res = await _service.deleteStageImage(widget.stageId, imageId);
      _changed = true;
      if (mounted) {
        mSnack(context, mStr(res['message'], 'تم حذف صورة المرحلة'));
      }
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _deletingIds.remove(imageId));
    }
  }

  void _openFullScreen(Map<String, dynamic> slot, Map<String, dynamic> image) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _StageImageViewer(
          slotName: mStr(slot['slotName'], 'خانة'),
          image: image,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: AppColors.classicBg(isDark),
        appBar: mAppBar(
          context,
          title: 'صور المرحلة',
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
              mAnchor(
                context,
                icon: Icons.photo_library_rounded,
                title: 'إرفاق صورة المرحلة — ${widget.stageName}',
                subtitle: _loading
                    ? 'جارٍ تحميل صور المرحلة…'
                    : '$_totalImages صورة في ${_slots.length} خانة'
                        '${_canManage ? '' : ' — الرفع لمسؤول المرحلة نفسه'}',
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: AppLoading(message: 'جارٍ تحميل صور المرحلة…'),
                )
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: AppError(message: _error!, onRetry: _load),
                )
              else if (_slots.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: AppEmpty(
                    message: 'لا خانات صور بعد',
                    hint: _canManage
                        ? 'لا منتجات في أمر التنفيذ بعد، فلا خانات صور'
                        : 'لم تُرفق صور لهذه المرحلة بعد',
                    icon: Icons.photo_library_rounded,
                    onRefresh: _load,
                  ),
                )
              else
                for (final slot in _slots) ...[
                  _slotCard(isDark, slot),
                  const SizedBox(height: 12),
                ],
            ],
          ),
        ),
        // العنصر الذهبي الممتلئ الوحيد: إرفاق صورة
        floatingActionButton: _canManage && _slots.isNotEmpty
            ? FloatingActionButton.extended(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                icon: _uploading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.navy,
                        ),
                      )
                    : const Icon(Icons.add_a_photo_rounded),
                label: Text(
                  _uploading ? 'جارٍ الرفع…' : 'إرفاق صورة',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                onPressed: _uploading ? null : _upload,
              )
            : null,
      ),
    );
  }

  Widget _slotCard(bool isDark, Map<String, dynamic> slot) {
    final images = mList(slot['images']);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: mStr(slot['slotName'], 'خانة'),
            subtitle: images.isEmpty
                ? 'لا صور بعد'
                : '${images.length} صورة',
            icon: Icons.widgets_rounded,
            accent: AppColors.classicGold(isDark),
            trailing: StatusBadge(
              label: images.isEmpty ? 'لا صور' : '${images.length} صورة',
              color: images.isEmpty
                  ? AppColors.classicText2(isDark)
                  : AppColors.classicGold(isDark),
              icon: Icons.photo_library_rounded,
              small: true,
            ),
          ),
          if (images.isEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.classicInner(isDark),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppColors.classicBorder(isDark)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.image_outlined,
                    size: 18,
                    color: AppColors.classicText2(isDark),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _canManage
                          ? 'لا صور في هذه الخانة بعد — أرفق صورة من الزر الذهبي.'
                          : 'لا صور في هذه الخانة بعد.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.classicText2(isDark),
                            fontSize: 12.5,
                            height: 1.5,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (images.isNotEmpty) ...[
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: images.length,
              itemBuilder: (context, i) => _thumb(isDark, slot, images[i]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _thumb(
    bool isDark,
    Map<String, dynamic> slot,
    Map<String, dynamic> image,
  ) {
    final url = ManufacturingService.imageUrl(image['url']);
    final imageId = mInt(image['imageId']);
    final deleting = _deletingIds.contains(imageId);
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: () => _openFullScreen(slot, image),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: url.isEmpty
                ? Container(
                    color: AppColors.classicInner(isDark),
                    child: Icon(
                      Icons.image_rounded,
                      color: AppColors.classicText2(isDark),
                      size: 28,
                    ),
                  )
                : Image.network(
                    url,
                    headers: ManufacturingService.imageHeaders,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, progress) =>
                        progress == null
                            ? child
                            : Container(
                                color: AppColors.classicInner(isDark),
                                child: Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.classicGold(isDark),
                                  ),
                                ),
                              ),
                    errorBuilder: (context, error, stack) => Container(
                      color: AppColors.classicInner(isDark),
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.classicText2(isDark),
                        size: 28,
                      ),
                    ),
                  ),
          ),
        ),
        if (_canManage)
          PositionedDirectional(
            top: 0,
            end: 0,
            // هدف لمس الحذف 44×44 كاملًا، والدائرة المرئية أصغر بداخله
            child: Semantics(
              button: true,
              label: 'حذف الصورة',
              child: GestureDetector(
                onTap: deleting ? null : () => _delete(image),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.classicError(isDark),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.classicLightCard
                              .withValues(alpha: 0.65),
                        ),
                      ),
                      child: deleting
                          ? const Padding(
                              padding: EdgeInsets.all(8),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.classicLightCard,
                              ),
                            )
                          : const Icon(
                              Icons.delete_outline_rounded,
                              size: 17,
                              color: AppColors.classicLightCard,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// اختيار خانة الرفع من خانات المنتج ومكوناته كما في Blazor —
/// الخانات ثابتة من بنود الأمر، ولا تُنشأ خانة حرة من التطبيق.
class _SlotPickerDialog extends StatefulWidget {
  final List<Map<String, dynamic>> slots;

  const _SlotPickerDialog({required this.slots});

  @override
  State<_SlotPickerDialog> createState() => _SlotPickerDialogState();
}

class _SlotPickerDialogState extends State<_SlotPickerDialog> {
  String? _selectedKey;
  String? _error;

  void _confirm() {
    for (final slot in widget.slots) {
      if (mStr(slot['slotKey']) == _selectedKey) {
        Navigator.pop(
          context,
          (mStr(slot['slotKey']), mStr(slot['slotName'])),
        );
        return;
      }
    }
    setState(() => _error = 'اختر خانة الصورة.');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IdentityDialog(
      icon: Icons.widgets_rounded,
      title: 'خانة الصورة',
      subtitle: 'خانة لكل مكوّن أو قطعة داخل المنتج',
      errorText: _error,
      actions: [
        IdentityDialogAction(
          label: 'تراجع',
          onPressed: () => Navigator.pop(context),
        ),
        IdentityDialogAction(
          label: 'متابعة',
          icon: Icons.arrow_back_rounded,
          filled: true,
          onPressed: _confirm,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.slots.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final slot in widget.slots)
                  MChip(
                    label: mStr(slot['slotName'], 'خانة'),
                    active: _selectedKey == mStr(slot['slotKey']),
                    onTap: () => setState(
                      () => _selectedKey = mStr(slot['slotKey']),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

/// عرض الصورة كاملة الشاشة مع التكبير وبيانات الرفع.
class _StageImageViewer extends StatelessWidget {
  final String slotName;
  final Map<String, dynamic> image;

  const _StageImageViewer({required this.slotName, required this.image});

  @override
  Widget build(BuildContext context) {
    final url = ManufacturingService.imageUrl(image['url']);
    final uploadedBy = mStr(image['uploadedBy']);
    return Scaffold(
      backgroundColor: AppColors.navyDark,
      appBar: AppBar(
        backgroundColor: AppColors.navyDark,
        foregroundColor: AppColors.classicText(true),
        elevation: 0,
        title: Text(
          slotName,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.classicText(true),
                fontWeight: FontWeight.w800,
              ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: url.isEmpty
                ? Icon(
                    Icons.image_rounded,
                    color: AppColors.classicText2(true),
                    size: 64,
                  )
                : InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4,
                    child: Center(
                      child: Image.network(
                        url,
                        headers: ManufacturingService.imageHeaders,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stack) => Icon(
                          Icons.broken_image_outlined,
                          color: AppColors.classicText2(true),
                          size: 64,
                        ),
                      ),
                    ),
                  ),
          ),
          if (uploadedBy.isNotEmpty || image['uploadedAt'] != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              child: Text(
                'رفعها ${uploadedBy.isEmpty ? '—' : uploadedBy}'
                '${image['uploadedAt'] != null ? ' بتاريخ ${mDateTimeText(image['uploadedAt'])}' : ''}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.goldLight,
                      fontSize: 12,
                    ),
              ),
            ),
        ],
      ),
    );
  }
}
