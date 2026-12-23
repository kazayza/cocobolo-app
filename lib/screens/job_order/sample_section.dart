import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_order_module_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import '../manufacturing/manufacturing_common.dart';

/// قسم العينة الواحدة — عينة العميل هي عينة أمر التنفيذ:
/// لقطة الأمر (مطلوبة؟ وصف وصورة وموعد اعتماد+٥ ومسؤول وتسليم)
/// ودفعة القشرة والدهان (إرسال واحد ومهلة رد ٥ أيام وقرار
/// العميل) في بطاقة واحدة أعلى الخطة وعلى أمر التنفيذ، ولا
/// ترتبط بمرحلة بعينها. الأفعال من أعلام الخادم فقط.
class SampleSection extends StatefulWidget {
  final int orderId;

  /// لقطة العينة من الخادم إن وصلت مع الشاشة الأم، وإلا تُجلب.
  final Map<String, dynamic>? initialSample;

  /// وضع اللقطة الثابتة للاختبارات الذهبية: عرض فقط بلا شبكة.
  final bool debugOnly;

  const SampleSection({
    super.key,
    required this.orderId,
    this.initialSample,
    this.debugOnly = false,
  });

  @override
  State<SampleSection> createState() => _SampleSectionState();
}

class _SampleSectionState extends State<SampleSection> {
  final JobOrderModuleService _service = JobOrderModuleService();

  Map<String, dynamic>? _sample;
  bool _loading = true;
  String? _error;
  bool _busy = false;
  String? _veneerPath;
  String? _paintPath;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  @override
  void initState() {
    super.initState();
    _sample = widget.initialSample;
    if (widget.debugOnly || widget.orderId <= 0) {
      _loading = false;
    } else if (_sample == null || _sample!['permissions'] == null) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load() async {
    if (widget.debugOnly) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getSample(widget.orderId);
      if (!mounted) return;
      setState(() {
        _sample = mMap(data['sample']);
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
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await action();
      if (!mounted) return;
      mSnack(context, mStr(res['message'], 'تم التسجيل.'));
      if (res['sample'] is Map) {
        setState(() => _sample = mMap(res['sample']));
      } else {
        await _load();
      }
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(bool veneer) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 88,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (veneer) {
        _veneerPath = picked.path;
      } else {
        _paintPath = picked.path;
      }
    });
  }

  Future<void> _confirmDecide(String status, String title, String body) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => IdentityDialog(
        icon: Icons.fact_check_rounded,
        title: title,
        subtitle: 'قرار العميل على عينتي القشرة والدهان',
        actions: [
          IdentityDialogAction(
            label: 'إلغاء',
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          IdentityDialogAction(
            label: 'تأكيد التسجيل',
            filled: true,
            danger: status == 'Rejected',
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
        child: Text(
          body,
          style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                height: 1.6,
              ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() => _service.decideSample(widget.orderId, status));
  }

  Widget _imageBox(String label, String url, {String? localPath}) {
    final isDark = _isDark;
    final hasLocal = localPath != null && localPath.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Container(
            height: 110,
            color: AppColors.classicInner(isDark),
            child: hasLocal
                ? Image.file(File(localPath), fit: BoxFit.cover)
                : url.isEmpty
                    ? Icon(
                        Icons.image_not_supported_rounded,
                        color: AppColors.classicHint(isDark),
                        size: 30,
                      )
                    : Image.network(
                        url,
                        fit: BoxFit.cover,
                        headers: JobOrderModuleService.imageHeaders,
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.broken_image_rounded,
                          color: AppColors.classicHint(isDark),
                          size: 30,
                        ),
                      ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final sample = _sample;
    final permissions = mMap(sample?['permissions']);
    final batch = sample?['batch'] is Map ? mMap(sample!['batch']) : null;
    final required = mBool(sample?['required']);
    final delivered = mStr(sample?['deliveredAt']).isNotEmpty;
    final canDeliver = mBool(permissions['canDeliver']);
    final canSend = mBool(permissions['canSend']);
    final canDecide = mBool(permissions['canDecide']);
    final canRelease = mBool(permissions['canRelease']);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'العينة',
            subtitle:
                'عينة العميل هي عينة أمر التنفيذ، في قسم واحد أعلى الخطة',
            icon: Icons.inventory_2_rounded,
            accent: AppColors.classicGold(isDark),
            trailing: sample == null
                ? null
                : StatusBadge(
                    label: mStr(sample['stateText'], 'غير مطلوبة'),
                    color: !required
                        ? AppColors.classicText2(isDark)
                        : delivered
                            ? AppColors.classicSuccess(isDark)
                            : AppColors.classicWarning(isDark),
                    icon: delivered
                        ? Icons.verified_rounded
                        : Icons.hourglass_top_rounded,
                    small: true,
                  ),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: AppLoading(message: 'جارٍ تحميل العينة…'),
            )
          else if (_error != null)
            AppError(message: _error!, onRetry: _load)
          else if (sample == null)
            Text(
              'لا توجد عينة مسجلة على أمر التنفيذ.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
            )
          else ...[
            if (mStr(sample['note']).isNotEmpty)
              mInfoLine(context, isDark, 'وصف العينة', mStr(sample['note'])),
            if (required) ...[
              mInfoLine(
                context,
                isDark,
                'موعد التسليم',
                mDateTimeText(sample['dueAt']),
                strong: true,
              ),
              mInfoLine(
                context,
                isDark,
                'المسؤول',
                mStr(sample['responsibleName'], 'غير مسجّل'),
              ),
              if (delivered)
                mInfoLine(
                  context,
                  isDark,
                  'سُلّمت في',
                  mDateTimeText(sample['deliveredAt']),
                ),
            ],
            if (mStr(sample['imagePath']).isNotEmpty) ...[
              const SizedBox(height: 8),
              _imageBox(
                'صورة العينة المطلوبة',
                JobOrderModuleService.imageUrl(sample['imagePath']),
              ),
            ],
            if (canDeliver) ...[
              const SizedBox(height: 10),
              GoldButton(
                label: 'تم تسليم العينة',
                icon: Icons.inventory_rounded,
                onPressed: _busy
                    ? null
                    : () => _run(
                          () => _service.deliverSample(widget.orderId),
                        ),
              ),
            ],
            const SizedBox(height: 14),
            Divider(color: AppColors.classicBorder(isDark), height: 1),
            const SizedBox(height: 12),
            AppSectionHeader(
              title: 'عينتا القشرة والدهان',
              subtitle:
                  'تُرسلان معًا في إرسال واحد، ومهلة رد العميل ٥ أيام',
              icon: Icons.palette_rounded,
              accent: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: 8),
            Text(
              mStr(sample['batchStatusText'], 'لم تُرسل العينات.'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w700,
                    height: 1.6,
                  ),
            ),
            if (batch != null &&
                (mStr(batch['veneerImagePath']).isNotEmpty ||
                    mStr(batch['paintImagePath']).isNotEmpty)) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _imageBox(
                      'عينة القشرة',
                      JobOrderModuleService.imageUrl(
                          batch['veneerImagePath']),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _imageBox(
                      'عينة الدهان',
                      JobOrderModuleService.imageUrl(batch['paintImagePath']),
                    ),
                  ),
                ],
              ),
            ],
            if (canSend) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _imageBox('صورة القشرة', '', localPath: _veneerPath),
                        const SizedBox(height: 6),
                        MActionButton(
                          label: _veneerPath == null
                              ? 'اختيار صورة القشرة'
                              : 'تغيير صورة القشرة',
                          icon: Icons.photo_library_rounded,
                          color: AppColors.classicGold(isDark),
                          onTap: _busy ? null : () => _pick(true),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _imageBox('صورة الدهان', '', localPath: _paintPath),
                        const SizedBox(height: 6),
                        MActionButton(
                          label: _paintPath == null
                              ? 'اختيار صورة الدهان'
                              : 'تغيير صورة الدهان',
                          icon: Icons.photo_library_rounded,
                          color: AppColors.classicGold(isDark),
                          onTap: _busy ? null : () => _pick(false),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              GoldButton(
                label: 'إرسال العينتين معًا',
                icon: Icons.send_rounded,
                onPressed: _busy || _veneerPath == null || _paintPath == null
                    ? null
                    : () => _run(
                          () => _service.sendSample(
                            widget.orderId,
                            veneerPath: _veneerPath!,
                            paintPath: _paintPath!,
                          ),
                        ),
              ),
            ],
            if (canDecide) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: MActionButton(
                      label: 'اعتمد العميل',
                      icon: Icons.verified_rounded,
                      color: AppColors.classicSuccess(isDark),
                      busy: _busy,
                      onTap: () => _confirmDecide(
                        'Approved',
                        'اعتماد العميل للعينتين',
                        'سيُسجَّل اعتماد العميل لعينتي القشرة والدهان.',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: MActionButton(
                      label: 'رفض العميل',
                      icon: Icons.cancel_rounded,
                      color: AppColors.classicError(isDark),
                      busy: _busy,
                      onTap: () => _confirmDecide(
                        'Rejected',
                        'رفض العميل للعينتين',
                        'سيُسجَّل رفض العميل، ويلزم إرسال جديد للعينتين معًا.',
                      ),
                    ),
                  ),
                ],
              ),
              if (canRelease) ...[
                const SizedBox(height: 8),
                MActionButton(
                  label: 'المتابعة بعد انتهاء المهلة',
                  icon: Icons.fast_forward_rounded,
                  color: AppColors.classicWarning(isDark),
                  busy: _busy,
                  onTap: () => _confirmDecide(
                    'Released',
                    'المتابعة بعد انتهاء المهلة',
                    'انتهت مهلة رد العميل، وستُسجَّل المتابعة في التنفيذ.',
                  ),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }
}
