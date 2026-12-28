import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/manufacturing_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'manufacturing_common.dart';

/// طلبات تغيير تاريخ المراحل المعلّقة — صندوق قرار أصحاب القرار
/// (الأدمن ومدير الإنتاج ومدير المصنع بحسب الخادم). من لا يملك
/// القرار يردّ عليه الخادم بـ403 فلا يظهر له مدخل الشاشة أصلًا،
/// وإن وصلها مباشرة رأى رسالة الخادم كما هي.
class DateChangeRequestsScreen extends StatefulWidget {
  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const DateChangeRequestsScreen({super.key, this.debugSnapshot});

  @override
  State<DateChangeRequestsScreen> createState() =>
      _DateChangeRequestsScreenState();
}

class _DateChangeRequestsScreenState extends State<DateChangeRequestsScreen> {
  final ManufacturingService _service = ManufacturingService();

  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  String? _error;
  final Set<int> _busyIds = {};

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _requests = mList(snapshot['requests']);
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
      final rows = await _service.getDateChangeRequests();
      if (!mounted) return;
      setState(() {
        _requests = rows;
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

  Future<void> _decide(Map<String, dynamic> request, bool approve) async {
    final requestId = mInt(request['requestId']);
    if (requestId <= 0 || _busyIds.contains(requestId)) return;
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: approve
          ? Icons.event_available_rounded
          : Icons.event_busy_rounded,
      title: approve ? 'الموافقة على تغيير التاريخ' : 'رفض تغيير التاريخ',
      subtitle:
          '${mStr(request['stageName'])} — ${mStr(request['clientName'])}',
      message: approve
          ? 'سيصبح تاريخ مرحلة ${mStr(request['stageName'])} من ${mDate(request['newStart'])} إلى ${mDate(request['newEnd'])}، '
              'وتُرحَّل المراحل اللاحقة غير البادئة بنفس الفرق ويُشعَر مسؤولوها '
              'ويُسجَّل التغيير باسمك ووقته. متابعة؟'
          : 'سيبقى التاريخ الحالي لمرحلة ${mStr(request['stageName'])} ساريًا كما هو. متابعة؟',
      confirmLabel: approve ? 'موافقة' : 'رفض الطلب',
      danger: !approve,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyIds.add(requestId));
    try {
      final res = await _service.decideDateChange(
        requestId,
        approve: approve,
      );
      if (mounted) {
        mSnack(
          context,
          mStr(
            res['message'],
            approve
                ? 'تمت الموافقة وتحدّث تاريخ المرحلة'
                : 'رُفض الطلب. التاريخ القديم ما زال ساريًا',
          ),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(requestId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'طلبات تغيير التاريخ',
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
            mAnchor(
              context,
              icon: Icons.event_repeat_rounded,
              title: 'طلبات تغيير تاريخ المراحل',
              subtitle: _loading
                  ? 'جارٍ تحميل الطلبات المعلّقة…'
                  : _requests.isEmpty
                      ? 'لا طلبات معلّقة الآن'
                      : '${_requests.length} طلب بانتظار القرار',
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل الطلبات…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (_requests.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: AppEmpty(
                  message: 'لا طلبات تغيير تاريخ معلّقة',
                  hint: 'طلبات مسؤولي المراحل ستظهر هنا للقرار',
                  icon: Icons.event_repeat_rounded,
                  onRefresh: _load,
                ),
              )
            else
              for (final request in _requests) ...[
                _requestCard(isDark, request),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  Widget _requestCard(bool isDark, Map<String, dynamic> request) {
    final textTheme = Theme.of(context).textTheme;
    final requestId = mInt(request['requestId']);
    final busy = _busyIds.contains(requestId);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مرحلة ${mStr(request['stageName'], '—')}',
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${mStr(request['clientName'], '—')}'
                      '${mIsMaintenance(request) ? ' — أمر الصيانة ${mMaintenanceNumber(request)}' : mStr(request['orderCode']).isNotEmpty ? ' — أمر التنفيذ ${mStr(request['orderCode'])}' : ''}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  children: [
                    if (mIsMaintenance(request)) mMaintenanceBadge(isDark),
                    mStatusBadge(isDark, request['status']),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _datePanel(
                  isDark,
                  label: 'التاريخ الحالي',
                  value:
                      '${mDate(request['oldStart'])} إلى ${mDate(request['oldEnd'])}',
                  color: AppColors.classicText2(isDark),
                  icon: Icons.event_rounded,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 18,
                    color: AppColors.classicGold(isDark),
                  ),
                ),
              ),
              Expanded(
                child: _datePanel(
                  isDark,
                  label: 'التاريخ المطلوب',
                  value:
                      '${mDate(request['newStart'])} إلى ${mDate(request['newEnd'])}',
                  color: AppColors.classicGold(isDark),
                  icon: Icons.event_available_rounded,
                  strong: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          mInfoLine(
            context,
            isDark,
            'طلبها',
            '${mStr(request['requestedBy'], '—')}'
                '${request['requestedAt'] != null ? ' بتاريخ ${mDateTimeText(request['requestedAt'])}' : ''}',
          ),
          if (mStr(request['reason']).isNotEmpty) ...[
            const SizedBox(height: 8),
            mInfoLine(context, isDark, 'السبب', mStr(request['reason'])),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: MActionButton(
                  label: 'موافقة',
                  icon: Icons.event_available_rounded,
                  color: AppColors.classicSuccess(isDark),
                  busy: busy,
                  onTap: () => _decide(request, true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MActionButton(
                  label: 'رفض',
                  icon: Icons.event_busy_rounded,
                  color: AppColors.classicError(isDark),
                  busy: busy,
                  onTap: () => _decide(request, false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
  Widget _datePanel(
    bool isDark, {
    required String label,
    required String value,
    required Color color,
    required IconData icon,
    bool strong = false,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: color,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicText(isDark),
              fontSize: 12.5,
              fontWeight: strong ? FontWeight.w900 : FontWeight.w600,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
