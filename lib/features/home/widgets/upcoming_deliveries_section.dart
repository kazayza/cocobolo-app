import 'package:flutter/material.dart';

import '../../../providers/auth_provider.dart';
import '../../../screens/delivery_details_screen.dart';
import '../../../screens/delivery_tracking_screen.dart';
import '../../../services/app_colors.dart';
import '../../../services/delivery_service.dart';
import '../../../services/design_tokens.dart';
import '../../../services/permission_service.dart';
import 'section_header.dart';

/// قسم «التسليمات القادمة» — التصميم المعتمد في الصور المرجعية:
/// ترويسة قسم + رابط «عرض الكل»، ثم بطاقات مسطّحة (بلا تدرّج ولا خط
/// زمني) لكل موعد: شارة اليوم على اليمين (اليوم/غدًا/اسم اليوم + التاريخ)،
/// اسم العميل ورقم الفاتورة والمنطقة في المنتصف، وشارة حالة مفرّغة على
/// اليسار («جاهز للتسليم» بالأخضر أو «قيد التجهيز» بالكهرماني).
/// البيانات: /api/delivery/home-upcoming — التاريخ المعروض هو DisplayDate
/// كما يحسبه الخادم لهذا المستخدم وصلاحيته؛ لا يُحسب ولا يُعدّل أي تاريخ
/// في العميل. البوابة: canViewDelivery، وأي فشل أو رفض يخفي القسم بصمت.
/// الضغط على بطاقة يفتح تفاصيل التسليم، و«عرض الكل» يفتح متابعة التسليمات.
class UpcomingDeliveriesSection extends StatefulWidget {
  const UpcomingDeliveriesSection({super.key, this.debugAppointments});

  /// حقن بيانات للاختبارات ولقطات التصميم فقط — null في التشغيل الفعلي
  @visibleForTesting
  final List<Map<String, dynamic>>? debugAppointments;

  @override
  State<UpcomingDeliveriesSection> createState() =>
      _UpcomingDeliveriesSectionState();
}

class _UpcomingDeliveriesSectionState
    extends State<UpcomingDeliveriesSection> {
  List<Map<String, dynamic>> _appointments = const [];

  bool get _canView => PermissionService().canViewDelivery;

  static const List<String> _weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<String> _months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.debugAppointments != null) {
      _appointments = widget.debugAppointments!;
    } else if (_canView) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final data = await DeliveryService().getHomeUpcoming();
      final list = ((data['appointments'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() => _appointments = list);
    } catch (_) {
      // قسم رئيسية اختياري — الفشل أو الرفض يخفيه بصمت
    }
  }

  /// كمية بصيغة بلازور (0.###): بلا أصفار زائدة
  static String _trimQty(double n) {
    if (n == n.roundToDouble()) return n.toInt().toString();
    return n
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  DateTime? _displayDate(Map<String, dynamic> appt) =>
      DateTime.tryParse((appt['DisplayDate'] ?? '').toString());

  int _dayDiff(DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return DateTime(day.year, day.month, day.day).difference(today).inDays;
  }

  /// تسمية اليوم النسبية — مرآة RelativeDayLabel في بلازور
  String _relativeLabel(DateTime day) {
    final diff = _dayDiff(day);
    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'غدًا';
    return _weekdays[day.weekday - 1];
  }

  void _openTracking(BuildContext context) {
    final auth = AuthProvider();
    if (auth.userId == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DeliveryTrackingScreen(
          userId: auth.userId!,
          username: auth.username ?? '',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_canView || _appointments.isEmpty) return const SizedBox.shrink();

    // التصميم المعتمد يعرض ثلاث بطاقات ثم «عرض الكل» للباقي
    final items = _appointments.take(3).toList();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: 'التسليمات القادمة',
          trailing: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            onTap: () => _openTracking(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                'عرض الكل',
                style: TextStyle(
                  color: AppColors.classicGold(isDark),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final appt in items) ...[
          _deliveryCard(context, appt),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _deliveryCard(BuildContext context, Map<String, dynamic> appt) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final auth = AuthProvider();
    final id = (appt['TransactionID'] as num?)?.toInt() ?? 0;
    final client = (appt['ClientName'] ?? '—').toString();
    final reference = (appt['ReferenceNumber'] ?? '').toString();
    final region =
        (appt['Region'] ?? appt['Area'] ?? appt['City'] ?? '').toString();
    final dt = _displayDate(appt);
    final diff = dt == null ? null : _dayDiff(dt);

    // شارة الحالة: الباك اند (cocobolo-api: getHomeUpcomingDeliveries)
    // لا يرسل أي حقل جاهزية ولا منطقة — لا نخترع «قيد التجهيز» أبدًا.
    // الجاهزية تُعرض فقط إن أضافها الخادم يومًا؛ وإلا شارة «متبقي X»
    // من RemainingQty الحقيقية (مثل سطر بلازور في Home.razor).
    final statusText = '${appt['DeliveryStatus'] ?? ''}'.toLowerCase();
    final hasReadiness = appt.containsKey('IsReadyToDeliver') ||
        appt.containsKey('ReadyToDeliver') ||
        appt.containsKey('IsReady') ||
        statusText == 'ready' ||
        statusText == 'preparing';
    final isReady = appt['IsReadyToDeliver'] == true ||
        appt['ReadyToDeliver'] == true ||
        appt['IsReady'] == true ||
        statusText == 'ready';
    final String chipLabel;
    final Color chipColor;
    if (hasReadiness) {
      chipLabel = isReady ? 'جاهز للتسليم' : 'قيد التجهيز';
      chipColor = isReady
          ? AppColors.classicSuccess(isDark)
          : AppColors.classicWarning(isDark);
    } else {
      final remaining = appt['RemainingQty'];
      final remainingText =
          remaining is num ? _trimQty(remaining.toDouble()) : '';
      chipLabel = remainingText.isEmpty ? 'قادم' : 'متبقي $remainingText';
      chipColor = AppColors.classicGold(isDark);
    }

    return Material(
      color: AppColors.classicCard(isDark),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: id == 0
            ? null
            : () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DeliveryDetailsScreen(
                      transactionId: id,
                      username: auth.username ?? '',
                    ),
                  ),
                );
              },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: Row(
            children: [
              // شارة اليوم على اليمين: التسمية النسبية الذهبية + التاريخ
              Container(
                width: 66,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Column(
                  children: [
                    Text(
                      dt == null
                          ? '—'
                          : diff != null && diff < 0
                              ? 'متأخر'
                              : _relativeLabel(dt),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                        color: diff != null && diff < 0
                            ? AppColors.classicError(isDark)
                            : AppColors.classicGold(isDark),
                      ),
                    ),
                    if (dt != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        '${dt.day} ${_months[dt.month - 1]}',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: AppColors.classicText2(isDark),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // العميل + الفاتورة + المنطقة
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reference.isEmpty
                          ? client
                          : '$client • فاتورة $reference',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.classicText(isDark),
                        height: 1.3,
                      ),
                    ),
                    if (region.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.place_outlined,
                            size: 12,
                            color: AppColors.classicText2(isDark),
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              region,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AppColors.classicText2(isDark),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // شارة الحالة المفرّغة على اليسار
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: chipColor.withValues(alpha: 0.7),
                  ),
                ),
                child: Text(
                  chipLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: chipColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
