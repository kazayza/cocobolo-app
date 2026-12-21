import 'package:http/http.dart' as http;

import '../services/app_colors.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:intl/date_symbol_data_local.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';

import '../constants.dart';
import '../services/icon_utils.dart';
import '../services/opportunities_service.dart';
import 'add_interaction_screen.dart';
import 'add_opportunity_screen.dart';
import '../core/auth/session_service.dart';
import '../widgets/design_kit.dart';
import '../services/design_tokens.dart';
import '../services/app_haptics.dart';
import '../features/home/widgets/staggered_reveal.dart';

class OpportunityDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> opportunity;
  final int userId;
  final String username;

  const OpportunityDetailsScreen({
    super.key,
    required this.opportunity,
    required this.userId,
    required this.username,
  });

  @override
  State<OpportunityDetailsScreen> createState() =>
      _OpportunityDetailsScreenState();
}

class _OpportunityDetailsScreenState extends State<OpportunityDetailsScreen> {
  final _service = OpportunitiesService();
  List<dynamic> timeline = [];
  bool _isLoading = true;
  bool _timelineError = false;
  late Map<String, dynamic> currentOpp;
  int _selectedTab = 0;
  final _pageController = PageController();
  bool _dateFormattingInitialized = false;

  @override
  void initState() {
    super.initState();
    currentOpp = Map<String, dynamic>.from(widget.opportunity);
    _loadTimeline();
    _initializeDateFormatting();
    _refreshOpportunityData();
  }

  Future<void> _initializeDateFormatting() async {
    await initializeDateFormatting('ar_SA', null);
    if (mounted) {
      setState(() => _dateFormattingInitialized = true);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  // ══════════════════════════════════════
  //  🔄 تحميل البيانات
  // ══════════════════════════════════════

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  Future<void> _loadTimeline() async {
    setState(() {
      _isLoading = true;
      _timelineError = false;
    });
    try {
      final data = await _service.getOpportunityTimeline(
        currentOpp['OpportunityID'],
      );
      if (mounted) {
        setState(() {
          timeline = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _timelineError = true;
        });
      }
    }
  }

  /// ✅ إعادة تحميل بيانات الفرصة بعد التعديل
  Future<void> _refreshOpportunityData() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/opportunities/${currentOpp['OpportunityID']}'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data != null && mounted) {
          setState(() => currentOpp = Map<String, dynamic>.from(data));
        }
      }
    } catch (e) {
      debugPrint('Error refreshing opportunity: $e');
    }
  }

  // ══════════════════════════════════════
  //  🔍 Getters مساعدة
  // ══════════════════════════════════════

  /// هل الفرصة خاسرة؟
  bool get _isLost {
    final stageAr = (currentOpp['StageNameAr'] ?? '').toString().toLowerCase();
    final stageEn = (currentOpp['StageName'] ?? '').toString().toLowerCase();
    return stageAr.contains('خسارة') ||
        stageAr.contains('خسار') ||
        stageAr.contains('مغلق') ||
        stageEn.contains('lost') ||
        stageEn.contains('closed lost');
  }

  /// سبب الخسارة
  String get _lossReason {
    return (currentOpp['LostReasonNameAr'] ??
            currentOpp['LostReasonName'] ??
            '')
        .toString()
        .trim();
  }

  /// ملاحظات الخسارة
  String get _lossNotes {
    return (currentOpp['LostNotes'] ?? '').toString().trim();
  }

  /// نسبة اكتمال البيانات
  double get _dataCompletionPercentage {
    int filled = 0;
    int total = 10;

    if (_hasValue(currentOpp['ClientName'])) filled++;
    if (_hasValue(currentOpp['Phone1'])) filled++;
    if (_hasValue(currentOpp['SourceID'])) filled++;
    if (_hasValue(currentOpp['EmployeeID'])) filled++;
    if (_hasValue(currentOpp['InterestedProduct'])) filled++;
    if (_hasValue(currentOpp['ExpectedValue']) &&
        currentOpp['ExpectedValue'] != 0)
      filled++;
    if (_hasValue(currentOpp['Location'])) filled++;
    if (_hasValue(currentOpp['CategoryID'])) filled++;
    if (_hasValue(currentOpp['NextFollowUpDate'])) filled++;
    if (_hasValue(currentOpp['Notes'])) filled++;

    return filled / total;
  }

  bool _hasValue(dynamic val) {
    if (val == null) return false;
    if (val is String && val.trim().isEmpty) return false;
    return true;
  }

  /// عدد أيام بدون تواصل
  int get _daysSinceLastContact {
    if (currentOpp['LastContactDate'] == null) return -1;
    try {
      final last = DateTime.parse(currentOpp['LastContactDate']);
      return DateTime.now().difference(last).inDays;
    } catch (_) {
      return -1;
    }
  }

  // ══════════════════════════════════════
  //  📞 دوال الاتصال
  // ══════════════════════════════════════

  Future<void> _makePhoneCall(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _openWhatsApp(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    String cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.startsWith('0')) {
      cleanPhone = '20${cleanPhone.substring(1)}';
    } else if (!cleanPhone.startsWith('20')) {
      cleanPhone = '20$cleanPhone';
    }
    final uri = Uri.parse('whatsapp://send?phone=$cleanPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      await launchUrl(
        Uri.parse('https://wa.me/$cleanPhone'),
        mode: LaunchMode.externalApplication,
      );
    }
  }

  Future<void> _shareOpportunity() async {
    final String shareText =
        '''
🏢 فرصة بيع - ${currentOpp['ClientName']}
📞 ${currentOpp['Phone1'] ?? ''}
📦 المنتج: ${currentOpp['InterestedProduct'] ?? '-'}
💰 القيمة: ${currentOpp['ExpectedValue'] ?? '0'} ج.م
📍 المرحلة: ${currentOpp['StageNameAr'] ?? '-'}
👤 المسؤول: ${currentOpp['EmployeeName'] ?? '-'}
📅 تاريخ الإضافة: ${_fmtDate(currentOpp['CreatedAt'])}
${currentOpp['Notes'] != null && currentOpp['Notes'].toString().isNotEmpty ? '💼 ملاحظات: ${currentOpp['Notes']}' : ''}
    ''';

    await Share.share(shareText, subject: 'تفاصيل فرصة البيع');
  }

  void _copyToClipboard(String? text) {
    if (text == null || text.isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const FaFaIcon(
              FontAwesomeIcons.copy,
              color: Colors.white,
              size: 14,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'تم نسخ: \u2066$text\u2069',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ══════════════════════════════════════
  //  🎨 ألوان مساعدة
  // ══════════════════════════════════════

  Color _getStageColor(String? colorHex) {
    if (colorHex == null || colorHex.isEmpty) {
      return AppColors.classicText2(_isDark);
    }
    try {
      final color = Color(int.parse(colorHex.replaceFirst('#', '0xFF')));
      if (_isDark && color.computeLuminance() < 0.18) {
        return Color.lerp(color, Colors.white, 0.42)!;
      }
      return color;
    } catch (e) {
      return AppColors.classicText2(_isDark);
    }
  }

  Color _getStatusColor(String? status) {
    final s = (status ?? '').toLowerCase();
    if (s.contains('مكتمل') || s.contains('closed')) return AppColors.classicSuccess(_isDark);
    if (s.contains('معلق') || s.contains('pending')) return AppColors.classicWarning(_isDark);
    if (s.contains('ملغي') || s.contains('cancelled')) return AppColors.classicError(_isDark);
    return AppColors.classicInfo(_isDark);
  }

  // ══════════════════════════════════════
  //  📱 بناء الواجهة الرئيسية
  // ══════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    if (!_dateFormattingInitialized) {
      return Scaffold(
        backgroundColor: AppColors.classicBg(_isDark),
        body: const AppLoading(message: 'جاري التحميل...'),
      );
    }

    final Color stageColor = _isLost
        ? AppColors.classicError(_isDark)
        : _getStageColor(currentOpp['StageColor']);

    return Scaffold(
      backgroundColor: AppColors.classicBg(_isDark),
      body: Column(
        children: [
          StaggeredReveal(index: 0, child: _buildEnhancedHeader(stageColor)),
          _buildTabBar(),
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (i) => setState(() => _selectedTab = i),
              children: [_buildDetailsTab(), _buildActivitiesTab()],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  // ══════════════════════════════════════
  //  🔷 الهيدر
  // ══════════════════════════════════════

  Widget _headerIconBtn(
    IconData icon,
    String tooltip,
    VoidCallback onTap, {
    Color color = const Color(0xFFF1EDE2),
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: () {
        AppHaptics.tap();
        onTap();
      },
      style: IconButton.styleFrom(
        fixedSize: const Size(40, 40),
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        foregroundColor: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: AppColors.gold.withValues(alpha: 0.45)),
        ),
      ),
      icon: Icon(icon, size: 19),
    );
  }

  Widget _headerChip(Widget leading, String text) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width - 32,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFF1EDE2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // هيدر كحلي متدرج مدمج بعرض الشاشة (نفس معاملة تفاصيل الليد):
  // رجوع/مشاركة/تعديل + هوية العميل + رقم ذهبي LTR + شارات منظمة.
  Widget _buildEnhancedHeader(Color stageColor) {
    String daysOpen = '';
    if (currentOpp['CreatedAt'] != null) {
      try {
        final created = DateTime.parse(currentOpp['CreatedAt'].toString());
        final days = DateTime.now().difference(created).inDays;
        if (days == 0) {
          daysOpen = 'اليوم';
        } else if (days == 1) {
          daysOpen = 'من يوم';
        } else if (days == 2) {
          daysOpen = 'من يومين';
        } else {
          daysOpen = 'منذ $days يوم';
        }
      } catch (_) {}
    }

    final stageLabel =
        (currentOpp['StageNameAr'] ?? currentOpp['StageName'] ?? '').toString();
    final phone = (currentOpp['Phone1'] ?? '').toString();
    final sourceRaw =
        (currentOpp['SourceNameAr'] ?? currentOpp['SourceName'] ?? '')
            .toString()
            .trim();
    final campaign =
        (currentOpp['AdTypeNameAr'] ?? currentOpp['AdTypeName'] ?? '')
            .toString()
            .trim();
    final topPad = MediaQuery.of(context).padding.top;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: AppGradients.identityHeader,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _headerIconBtn(
                  Icons.arrow_forward_rounded,
                  'رجوع',
                  () => Navigator.pop(context, true),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'تفاصيل الفرصة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: Color(0xFFF1EDE2),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _headerIconBtn(
                  Icons.share_rounded,
                  'مشاركة',
                  _shareOpportunity,
                  color: AppColors.goldLight,
                ),
                const SizedBox(width: 8),
                _headerIconBtn(Icons.edit_rounded, 'تعديل', () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AddOpportunityScreen(
                        userId: widget.userId,
                        username: widget.username,
                        opportunityToEdit: currentOpp,
                      ),
                    ),
                  );
                  if (result == true) {
                    await _refreshOpportunityData();
                    await _loadTimeline();
                  }
                }),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.gold, width: 2.5),
                  ),
                  child: Center(
                    child: _isLost
                        ? const FaIcon(
                            FontAwesomeIcons.xmark,
                            color: Colors.white,
                            size: 22,
                          )
                        : Text(
                            _getInitials(
                              (currentOpp['ClientName'] ?? 'CL').toString(),
                            ),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: AppColors.goldLight,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (currentOpp['ClientName'] ?? 'بدون اسم').toString(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          height: 1.25,
                        ),
                      ),
                      if (phone.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Flexible(
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    phone,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.4,
                                      color: AppColors.goldLight,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            AppIconChip(
                              icon: Icons.copy_rounded,
                              color: Colors.white,
                              tooltip: 'نسخ الرقم',
                              onTap: () => _copyToClipboard(phone),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (stageLabel.isNotEmpty)
                            StatusBadge(
                              label: stageLabel,
                              color: stageColor,
                              filled: true,
                            ),
                          if (daysOpen.isNotEmpty)
                            _headerChip(
                              const Icon(
                                Icons.schedule_rounded,
                                color: AppColors.goldLight,
                                size: 13,
                              ),
                              'مفتوحة $daysOpen',
                            ),
                          if (currentOpp['CreatedAt'] != null)
                            _headerChip(
                              const Icon(
                                Icons.calendar_today_rounded,
                                color: AppColors.goldLight,
                                size: 13,
                              ),
                              _fmtDate(currentOpp['CreatedAt']),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Divider(
              height: 1,
              thickness: 1,
              color: AppColors.gold.withValues(alpha: 0.28),
            ),
            const SizedBox(height: 12),
            // القيمة + المصدر (أيقونة أصلية جنب خليته) + الحملة
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _headerChip(
                  const Icon(
                    Icons.payments_rounded,
                    color: AppColors.goldLight,
                    size: 14,
                  ),
                  'القيمة المتوقعة: ${currentOpp['ExpectedValue'] ?? '0'} ج.م',
                ),
                if (sourceRaw.isNotEmpty) _sourceChip(sourceRaw),
                if (campaign.isNotEmpty)
                  _headerChip(
                    const Icon(
                      Icons.campaign_rounded,
                      color: AppColors.goldLight,
                      size: 14,
                    ),
                    'الحملة: $campaign',
                  ),
              ],
            ),
            if (_hasValue(currentOpp['Phone2'])) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.call_rounded,
                    size: 14,
                    color: Colors.white70,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          currentOpp['Phone2'].toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  AppIconChip(
                    icon: Icons.call_rounded,
                    color: AppColors.successLight,
                    tooltip: 'اتصال',
                    onTap: () =>
                        _makePhoneCall(currentOpp['Phone2']?.toString()),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppIconChip(
                    icon: Icons.copy_rounded,
                    color: Colors.white,
                    tooltip: 'نسخ الرقم',
                    onTap: () =>
                        _copyToClipboard(currentOpp['Phone2']?.toString()),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════
  //  🔴 بانر الخسارة
  // ══════════════════════════════════════

  Widget _buildLossBanner() {
    final theme = Theme.of(context);
    return AppCard(
      color: AppColors.classicError(_isDark).withValues(alpha: 0.07),
      child: Column(
        children: [
          // العنوان
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.classicError(_isDark).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cancel_rounded,
                  color: AppColors.classicError(_isDark),
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تم خسارة هذه الفرصة',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.classicError(_isDark),
                      ),
                    ),
                    Text(
                      'الفرصة مغلقة ولم تتحول لصفقة',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // سبب الخسارة
          if (_lossReason.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.classicError(_isDark).withValues(alpha: 0.06),
                borderRadius: AppRadius.all(AppRadius.md),
                border: Border.all(
                  color: AppColors.classicError(_isDark).withValues(alpha: 0.2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: AppColors.classicError(_isDark),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'سبب الخسارة:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.classicError(_isDark),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _lossReason,
                    style: TextStyle(
                      fontSize: 14,
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ملاحظات الخسارة
          if (_lossNotes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.classicWarning(_isDark).withValues(alpha: 0.07),
                borderRadius: AppRadius.all(AppRadius.md),
                border: Border.all(
                  color: AppColors.classicWarning(_isDark).withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.notes_rounded, size: 16, color: AppColors.classicWarning(_isDark)),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تفاصيل الخسارة:',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.classicWarning(_isDark),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _lossNotes,
                          style: TextStyle(
                            fontSize: 13,
                            color: theme.colorScheme.onSurface,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          // لو مفيش سبب
          if (_lossReason.isEmpty && _lossNotes.isEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.classicWarning(_isDark).withValues(alpha: 0.08),
                borderRadius: AppRadius.all(AppRadius.sm),
                border: Border.all(
                  color: AppColors.classicWarning(_isDark).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: AppColors.classicWarning(_isDark),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'لم يتم تسجيل سبب الخسارة',
                      style: TextStyle(fontSize: 12, color: AppColors.classicWarning(_isDark)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ).animate().fadeIn(duration: 400.ms).slideY(begin: -0.1);
  }

  // ══════════════════════════════════════
  //  ⚠️ تنبيه بدون تواصل
  // ══════════════════════════════════════

  Widget _buildNoContactWarning() {
    final days = _daysSinceLastContact;
    if (days < 7) return const SizedBox.shrink();

    Color warningColor;
    String warningText;
    dynamic warningIcon;

    if (days >= 30) {
      warningColor = AppColors.classicError(_isDark);
      warningText = '⚠️ لم يتم التواصل منذ $days يوم!';
      warningIcon = FontAwesomeIcons.triangleExclamation;
    } else if (days >= 14) {
      warningColor = AppColors.classicWarning(_isDark);
      warningText = '⏰ لم يتم التواصل منذ $days يوم';
      warningIcon = FontAwesomeIcons.clockRotateLeft;
    } else {
      warningColor = AppStatus.overdue;
      warningText = '📌 آخر تواصل من $days أيام';
      warningIcon = FontAwesomeIcons.bell;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        color: warningColor.withValues(alpha: 0.08),
        child: Row(
          children: [
            compatIcon(warningIcon, color: warningColor, size: 16),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                warningText,
                style: TextStyle(
                  color: warningColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ).animate().fadeIn().slideX(begin: 0.05),
    );
  }

  // ══════════════════════════════════════
  //  📊 نسبة اكتمال البيانات
  // ══════════════════════════════════════

  Widget _buildCompletionBar() {
    final percentage = _dataCompletionPercentage;
    final percentInt = (percentage * 100).toInt();

    Color barColor;
    if (percentage >= 0.8) {
      barColor = AppColors.classicSuccess(_isDark);
    } else if (percentage >= 0.5) {
      barColor = AppColors.classicWarning(_isDark);
    } else {
      barColor = AppColors.classicError(_isDark);
    }

    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSectionHeader(
              title: 'اكتمال البيانات',
              icon: Icons.pie_chart_rounded,
              accent: barColor,
              trailing: Text(
                '$percentInt%',
                style: TextStyle(
                  color: barColor,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: percentage,
                backgroundColor: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.5),
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
                minHeight: 6,
              ),
            ),
          ],
        ),
      ).animate().fadeIn(delay: 200.ms),
    );
  }

  // ══════════════════════════════════════
  //  📋 تبويب التفاصيل
  // ══════════════════════════════════════

  Widget _buildDetailsTab() {
    // حالة المتابعة
    String followUpText = 'غير محدد';
    Color followUpColor = AppColors.classicText2(_isDark);
    dynamic followUpIcon = FontAwesomeIcons.calendar;

    if (currentOpp['NextFollowUpDate'] != null) {
      try {
        final followDate = DateTime.parse(currentOpp['NextFollowUpDate']);
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final followDateOnly = DateTime(
          followDate.year,
          followDate.month,
          followDate.day,
        );
        final difference = followDateOnly.difference(today).inDays;
        final dateStr = _fmtDateShort(followDate);

        if (difference < 0) {
          followUpText = 'متأخرة من ${difference.abs()} يوم ($dateStr)';
          followUpColor = AppColors.classicError(_isDark);
          followUpIcon = FontAwesomeIcons.triangleExclamation;
        } else if (difference == 0) {
          followUpText = 'اليوم $dateStr';
          followUpColor = AppColors.classicWarning(_isDark);
          followUpIcon = FontAwesomeIcons.bell;
        } else if (difference == 1) {
          followUpText = 'غداً $dateStr';
          followUpColor = AppColors.classicInfo(_isDark);
          followUpIcon = FontAwesomeIcons.clock;
        } else {
          followUpText = 'بعد $difference يوم ($dateStr)';
          followUpColor = AppColors.classicSuccess(_isDark);
          followUpIcon = FontAwesomeIcons.calendarCheck;
        }
      } catch (_) {}
    }

    // آخر تواصل
    String lastContactText = 'لا يوجد';
    if (currentOpp['LastContactDate'] != null) {
      try {
        final lastDate = DateTime.parse(currentOpp['LastContactDate']);
        final days = DateTime.now().difference(lastDate).inDays;
        final lastDateStr = _fmtDateShort(lastDate);

        if (days == 0)
          lastContactText = 'اليوم ($lastDateStr)';
        else if (days == 1)
          lastContactText = 'من يوم ($lastDateStr)';
        else if (days == 2)
          lastContactText = 'من يومين ($lastDateStr)';
        else
          lastContactText = 'من $days يوم ($lastDateStr)';
      } catch (_) {}
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ✅ بانر الخسارة
          if (_isLost) ...[
            _buildLossBanner(),
            const SizedBox(height: AppSpacing.lg),
          ],

          // ✅ تنبيه بدون تواصل
          if (!_isLost) _buildNoContactWarning(),

          // ✅ نسبة اكتمال البيانات
          _buildCompletionBar(),

          // الإحصائيات
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: AppStatCard(
                    value: '${currentOpp['ExpectedValue'] ?? '0'}',
                    label: 'القيمة المتوقعة',
                    icon: Icons.payments_rounded,
                    color: AppColors.gold,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppStatCard(
                    value: timeline.length.toString(),
                    label: 'التواصلات',
                    icon: Icons.forum_rounded,
                    color: AppColors.classicInfo(_isDark),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppStatCard(
                    value: currentOpp['FirstContactDate'] != null
                        ? _fmtDateShort(currentOpp['FirstContactDate'])
                        : '-',
                    label: 'أول تواصل',
                    icon: Icons.event_available_rounded,
                    color: AppColors.classicInfo(_isDark),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.xl),

          // موعد المتابعة
          if (!_isLost)
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              color: followUpColor.withValues(alpha: 0.08),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: followUpColor.withValues(alpha: 0.15),
                      borderRadius: AppRadius.all(AppRadius.sm),
                    ),
                    child: compatIcon(
                      followUpIcon,
                      color: followUpColor,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'موعد المتابعة القادمة',
                          style: TextStyle(color: followUpColor, fontSize: 12),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          followUpText,
                          style: TextStyle(
                            color: followUpColor,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          if (!_isLost) const SizedBox(height: AppSpacing.md),

          // آخر تواصل
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            color: AppColors.classicWarning(_isDark).withValues(alpha: 0.08),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.classicWarning(_isDark).withValues(alpha: 0.15),
                    borderRadius: AppRadius.all(AppRadius.sm),
                  ),
                  child: FaIcon(
                    FontAwesomeIcons.clockRotateLeft,
                    color: AppColors.classicWarning(_isDark),
                    size: 18,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'آخر تواصل',
                        style: TextStyle(
                          color: AppColors.classicWarning(_isDark),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        lastContactText,
                        style: TextStyle(
                          color: AppColors.classicWarning(_isDark),
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.xl),

          // ✅ بيانات العميل (عنوان + إيميل)
          if (_hasValue(currentOpp['Address']) ||
              _hasValue(currentOpp['Email']))
            _buildDetailSection('بيانات العميل', FontAwesomeIcons.addressCard, [
              if (_hasValue(currentOpp['Address']))
                _buildDetailRow(
                  'العنوان',
                  currentOpp['Address'].toString(),
                  FontAwesomeIcons.locationDot,
                ),
              if (_hasValue(currentOpp['Email']))
                _buildDetailRow(
                  'البريد الإلكتروني',
                  currentOpp['Email'].toString(),
                  FontAwesomeIcons.envelope,
                  ltr: true,
                ),
            ]),

          if (_hasValue(currentOpp['Address']) ||
              _hasValue(currentOpp['Email']))
            const SizedBox(height: AppSpacing.xl),

          // معلومات الفرصة
          _buildDetailSection('معلومات الفرصة', FontAwesomeIcons.infoCircle, [
            _buildDetailRow(
              'المنتج المهتم به',
              (currentOpp['InterestedProduct'] ?? '-').toString(),
              FontAwesomeIcons.box,
            ),
            _buildDetailRow(
              'الموقع',
              (currentOpp['Location'] ?? '-').toString(),
              FontAwesomeIcons.locationDot,
            ),
            _buildDetailRow(
              'فئة الاهتمام',
              (currentOpp['CategoryNameAr'] ?? '-').toString(),
              FontAwesomeIcons.tags,
            ),
            _buildAmountDetailRow(
              'القيمة المتوقعة',
              '${currentOpp['ExpectedValue'] ?? '0'} ج.م',
              FontAwesomeIcons.coins,
            ),
          ]),

          const SizedBox(height: AppSpacing.xl),

          // الحالة
          _buildDetailSection('الحالة', FontAwesomeIcons.timeline, [
            _buildStatusRow(
              'المرحلة',
              (currentOpp['StageNameAr'] ?? '-').toString(),
              _isLost
                  ? AppColors.classicError(_isDark)
                  : _getStageColor(currentOpp['StageColor']),
            ),
            _buildStatusRow(
              'حالة التواصل',
              (currentOpp['StatusNameAr'] ?? '-').toString(),
              _getStatusColor(currentOpp['StatusNameAr']),
            ),
            _buildDetailRow(
              'الموظف المسؤول',
              (currentOpp['EmployeeName'] ?? '-').toString(),
              FontAwesomeIcons.userTie,
            ),
          ]),

          const SizedBox(height: AppSpacing.xl),

          // ✅ الملاحظات
          if (_hasValue(currentOpp['Notes']))
            _buildNotesCard(
              title: 'ملخص التواصل',
              icon: FontAwesomeIcons.commentDots,
              color: AppColors.classicWarning(_isDark),
              text: currentOpp['Notes'].toString(),
            ),

          if (_hasValue(currentOpp['Notes']))
            const SizedBox(height: AppSpacing.lg),

          // ✅ التوجيهات
          if (_hasValue(currentOpp['Guidance']))
            _buildNotesCard(
              title: 'توجيهات المتابعة',
              icon: FontAwesomeIcons.compass,
              color: AppColors.classicInfo(_isDark),
              text: currentOpp['Guidance'].toString(),
            ),

          const SizedBox(height: 80),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  //  💬 تبويب النشاطات
  // ══════════════════════════════════════

  Widget _buildActivitiesTab() {
    if (_isLoading) return const AppLoading();
    if (_timelineError && timeline.isEmpty) {
      return AppError(
        message: 'تعذر تحميل سجل التواصلات',
        onRetry: _loadTimeline,
      );
    }
    if (timeline.isEmpty) {
      return AppEmpty(
        message: 'لا يوجد سجل تواصل',
        hint: 'ابدأ بإضافة أول تواصل',
        icon: Icons.event_busy_rounded,
        onRefresh: _loadTimeline,
      );
    }
    return RefreshIndicator(
      color: AppColors.gold,
      onRefresh: _loadTimeline,
      child: ListView.builder(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: timeline.length,
        itemBuilder: (context, index) => StaggeredReveal(
          index: index > 6 ? 6 : index,
          child: _buildTimelineCard(timeline[index], index),
        ),
      ),
    );
  }

  Widget _buildTimelineCard(dynamic item, int index) {
    final theme = Theme.of(context);
    final date = DateTime.parse(item['InteractionDate']);
    final bool hasStageChange =
        item['StageBefore'] != null &&
        item['StageAfter'] != null &&
        item['StageBefore'] != item['StageAfter'];

    String contactType = 'تواصل';
    dynamic contactIcon = FontAwesomeIcons.comment;
    Color contactColor = AppColors.classicInfo(_isDark);

    final statusId = item['StatusID'];
    final statusNameAr = item['StatusNameAr'] ?? '';

    switch (statusId) {
      case 1:
        contactType = 'أول تواصل';
        contactIcon = FontAwesomeIcons.starOfLife;
        contactColor =
            _isDark ? AppColors.infoLight : AppColors.classicInfo(false);
        break;
      case 2:
        contactType = 'تم الاتصال';
        contactIcon = FontAwesomeIcons.phoneVolume;
        contactColor = AppColors.classicSuccess(_isDark);
        break;
      case 4:
        contactType = 'عميل قديم';
        contactIcon = FontAwesomeIcons.userClock;
        contactColor = AppColors.classicWarning(_isDark);
        break;
      case 5:
        contactType = 'زيارة المعرض';
        contactIcon = FontAwesomeIcons.store;
        contactColor =
            _isDark ? AppPalette.purple200 : AppStatus.editPending;
        break;
      case 6:
        contactType = 'رسالة واتساب';
        contactIcon = FontAwesomeIcons.commentDots;
        contactColor = AppColors.whatsapp;
        break;
      default:
        contactType = statusNameAr.isNotEmpty ? statusNameAr : 'تواصل';
    }

    final sourceName = (item['SourceName'] ?? '').toString().toLowerCase();
    dynamic sourceIcon = FontAwesomeIcons.comment;
    if (sourceName.contains('whatsapp') || sourceName.contains('واتساب')) {
      sourceIcon = FontAwesomeIcons.whatsapp;
    } else if (sourceName.contains('phone') ||
        sourceName.contains('مكالمة') ||
        sourceName.contains('هاتف')) {
      sourceIcon = FontAwesomeIcons.phone;
    } else if (sourceName.contains('facebook') ||
        sourceName.contains('فيسبوك')) {
      sourceIcon = FontAwesomeIcons.facebook;
    } else if (sourceName.contains('showroom') ||
        sourceName.contains('معرض') ||
        sourceName.contains('زيارة')) {
      sourceIcon = FontAwesomeIcons.store;
    }

    final bool isFirstInteraction = index == timeline.length - 1;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: contactColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(color: contactColor, width: 2),
                  ),
                  child: Center(
                    child: compatIcon(
                      contactIcon,
                      color: contactColor,
                      size: 14,
                    ),
                  ),
                ),
                if (index != timeline.length - 1)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // الهيدر
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: contactColor.withValues(alpha: 0.06),
                      ),
                      child: Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: contactColor.withValues(alpha: 0.15),
                                borderRadius: AppRadius.all(AppRadius.pill),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  compatIcon(
                                    contactIcon,
                                    color: contactColor,
                                    size: 10,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      isFirstInteraction
                                          ? 'أول تواصل'
                                          : contactType,
                                      style: TextStyle(
                                        color: contactColor,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.5),
                              borderRadius: AppRadius.all(AppRadius.pill),
                            ),
                            child: compatIcon(
                              sourceIcon,
                              color: theme.colorScheme.onSurfaceVariant,
                              size: 10,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _fmtDate(date),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // المحتوى
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              FaIcon(
                                FontAwesomeIcons.userTie,
                                color: AppColors.gold,
                                size: 11,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  (item['EmployeeName'] ?? 'النظام').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.gold,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          if (_hasValue(item['Summary']))
                            Text(
                              item['Summary'].toString(),
                              style: TextStyle(
                                color: theme.colorScheme.onSurface,
                                fontSize: 13,
                              ),
                            ),
                          if (hasStageChange) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: AppColors.classicInfo(_isDark).withValues(alpha: 0.08),
                                borderRadius: AppRadius.all(AppRadius.sm),
                                border: Border.all(
                                  color: AppColors.classicInfo(_isDark).withValues(alpha: 0.25),
                                ),
                              ),
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                runSpacing: 6,
                                children: [
                                  FaIcon(
                                    FontAwesomeIcons.arrowRightArrowLeft,
                                    size: 12,
                                    color: AppColors.classicInfo(_isDark),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.classicInfo(_isDark).withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: AppRadius.all(AppRadius.xs),
                                    ),
                                    child: Text(
                                      item['StageBefore']!,
                                      style: TextStyle(
                                        color: AppColors.classicInfo(_isDark),
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: FaIcon(
                                      FontAwesomeIcons.arrowRight,
                                      size: 10,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.classicSuccess(_isDark).withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: AppRadius.all(AppRadius.xs),
                                    ),
                                    child: Text(
                                      item['StageAfter']!,
                                      style: TextStyle(
                                        color: AppColors.classicSuccess(_isDark),
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (_hasValue(item['Notes'])) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: AppColors.classicWarning(_isDark).withValues(
                                  alpha: 0.06,
                                ),
                                borderRadius: AppRadius.all(AppRadius.sm),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FaIcon(
                                    FontAwesomeIcons.noteSticky,
                                    size: 11,
                                    color: AppColors.classicWarning(_isDark),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      item['Notes'].toString(),
                                      style: TextStyle(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  //  🔽 البار السفلي
  // ══════════════════════════════════════

  Widget _bottomAction(
    Widget icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return Material(
      color: color.withValues(alpha: 0.09),
      borderRadius: AppRadius.all(AppRadius.lg),
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        borderRadius: AppRadius.all(AppRadius.lg),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: AppRadius.all(AppRadius.lg),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: color,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: AppColors.classicBg(_isDark),
        border: Border(
          top: BorderSide(color: AppColors.gold.withValues(alpha: 0.35)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: _bottomAction(
                Icon(
                  Icons.call_rounded,
                  size: 18,
                  color: AppColors.classicSuccess(_isDark),
                ),
                'اتصال',
                AppColors.classicSuccess(_isDark),
                () => _makePhoneCall(currentOpp['Phone1']?.toString()),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _bottomAction(
                const FaIcon(
                  FontAwesomeIcons.whatsapp,
                  size: 18,
                  color: AppColors.whatsapp,
                ),
                'واتساب',
                AppColors.whatsapp,
                () => _openWhatsApp(currentOpp['Phone1']?.toString()),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _bottomAction(
                Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: _isDark ? AppColors.goldLight : AppColors.goldDark,
                ),
                'تواصل',
                AppColors.classicGold(_isDark),
                () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AddInteractionScreen(
                        userId: widget.userId,
                        username: widget.username,
                        preSelectedPartyId: currentOpp['PartyID'],
                        preSelectedOpportunityId: currentOpp['OpportunityID'],
                      ),
                    ),
                  );
                  if (result == true) {
                    await _refreshOpportunityData();
                    await _loadTimeline();
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════
  //  🧩 Widgets مشتركة
  // ══════════════════════════════════════

  // ── المصدر: تسمية عربية موحدة FB/IG/WA + أيقونة أصلية جنب خليته ──
  ({FaIconData? fa, IconData icon, String label, Color color}) _platformOf(
    String raw,
  ) {
    final v = raw.trim().toLowerCase();
    bool has(List<String> ks) => ks.any(v.contains);
    if (v == 'fb' || has(['facebook', 'فيسبوك', 'فيس بوك', 'meta', 'ميتا'])) {
      return (
        fa: FontAwesomeIcons.facebookF,
        icon: Icons.facebook,
        label: 'فيسبوك',
        color: const Color(0xFF1877F2),
      );
    }
    if (v == 'ig' ||
        v == 'insta' ||
        has(['instagram', 'انستجرام', 'إنستجرام', 'انستا'])) {
      return (
        fa: FontAwesomeIcons.instagram,
        icon: Icons.camera_alt_rounded,
        label: 'إنستجرام',
        color: const Color(0xFFE1306C),
      );
    }
    if (v == 'wa' || has(['whatsapp', 'واتساب', 'واتس'])) {
      return (
        fa: FontAwesomeIcons.whatsapp,
        icon: Icons.chat_rounded,
        label: 'واتساب',
        color: const Color(0xFF25D366),
      );
    }
    if (v == 'tt' || has(['tiktok', 'تيك توك', 'تيكتوك'])) {
      return (
        fa: FontAwesomeIcons.tiktok,
        icon: Icons.music_note_rounded,
        label: 'تيك توك',
        color: const Color(0xFFF1EDE2),
      );
    }
    if (v == 'yt' || has(['youtube', 'يوتيوب'])) {
      return (
        fa: FontAwesomeIcons.youtube,
        icon: Icons.play_circle_rounded,
        label: 'يوتيوب',
        color: const Color(0xFFFF0000),
      );
    }
    if (v == 'tg' || has(['telegram', 'تليجرام', 'تلغرام'])) {
      return (
        fa: FontAwesomeIcons.telegram,
        icon: Icons.send_rounded,
        label: 'تليجرام',
        color: const Color(0xFF229ED9),
      );
    }
    if (has(['google', 'جوجل', 'قوقل'])) {
      return (
        fa: FontAwesomeIcons.google,
        icon: Icons.search_rounded,
        label: 'جوجل',
        color: const Color(0xFF4285F4),
      );
    }
    if (has(['snapchat', 'سناب'])) {
      return (
        fa: FontAwesomeIcons.snapchat,
        icon: Icons.camera_rounded,
        label: 'سناب شات',
        color: const Color(0xFFB7A600),
      );
    }
    if (has(['twitter', 'تويتر']) || v == 'x') {
      return (
        fa: FontAwesomeIcons.xTwitter,
        icon: Icons.alternate_email_rounded,
        label: 'إكس',
        color: const Color(0xFFF1EDE2),
      );
    }
    if (has(['website', 'web', 'موقع', 'الموقع'])) {
      return (
        fa: FontAwesomeIcons.globe,
        icon: Icons.language_rounded,
        label: 'الموقع الإلكتروني',
        color: AppColors.goldLight,
      );
    }
    if (has(['manual', 'يدوي', 'يدوى'])) {
      return (
        fa: null,
        icon: Icons.edit_note_rounded,
        label: 'إدخال يدوي',
        color: AppColors.goldLight,
      );
    }
    if (has(['phone', 'call', 'اتصال', 'هاتف', 'مكالمة'])) {
      return (
        fa: null,
        icon: Icons.call_rounded,
        label: 'اتصال هاتفي',
        color: AppColors.goldLight,
      );
    }
    if (has(['referral', 'ترشيح'])) {
      return (
        fa: FontAwesomeIcons.userGroup,
        icon: Icons.group_rounded,
        label: 'ترشيح',
        color: AppColors.goldLight,
      );
    }
    if (has(['showroom', 'معرض', 'زيارة'])) {
      return (
        fa: FontAwesomeIcons.store,
        icon: Icons.storefront_rounded,
        label: 'زيارة المعرض',
        color: AppColors.goldLight,
      );
    }
    return (
      fa: null,
      icon: Icons.public_rounded,
      label: raw.trim(),
      color: AppColors.goldLight,
    );
  }

  Widget _sourceChip(String raw) {
    final pl = _platformOf(raw);
    // الشريحة على هيدر كحلي دائمًا: اللون الداكن يُفتَّح
    final ink = pl.color.computeLuminance() < 0.18
        ? Color.lerp(pl.color, Colors.white, 0.45)!
        : pl.color;
    return _headerChip(
      pl.fa != null
          ? FaIcon(pl.fa, size: 14, color: ink)
          : Icon(pl.icon, size: 14, color: ink),
      'المصدر: ${pl.label}',
    );
  }

  Widget _buildTabBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 2),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.card(_isDark),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.cardBorder(_isDark)),
        ),
        child: Row(
          children: [
            _buildTabItem('تفاصيل الفرصة', 0),
            _buildTabItem('سجل التواصلات', 1),
          ],
        ),
      ),
    );
  }

  Widget _buildTabItem(String title, int index) {
    final bool isSelected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          AppHaptics.selection();
          setState(() => _selectedTab = index);
          _pageController.animateToPage(
            index,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.navy : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            border: isSelected
                ? Border.all(color: AppColors.gold.withValues(alpha: 0.55))
                : null,
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                maxLines: 1,
                style: TextStyle(
                  color: isSelected
                      ? AppColors.goldLight
                      : AppColors.textSecondary(_isDark),
                  fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // قسم منظم: شبكة موسومة عمودين، والخلايا الفارغة مخفية،
  // والقسم كله يختفي لو كل خلاياه فارغة.
  Widget _buildDetailSection(
    String title,
    dynamic icon,
    List<Widget> children,
  ) {
    final visible = children.where((w) => w is! SizedBox).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    final dividerColor = AppColors.textSecondary(_isDark)
        .withValues(alpha: 0.14);
    final rows = <Widget>[];
    for (var i = 0; i < visible.length; i += 2) {
      final pair = visible.skip(i).take(2).toList();
      if (rows.isNotEmpty) {
        rows.add(Divider(height: 1, thickness: 1, color: dividerColor));
        rows.add(const SizedBox(height: 10));
      }
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: pair[0]),
              if (pair.length == 2) ...[
                VerticalDivider(
                  width: 25,
                  thickness: 1,
                  indent: 2,
                  endIndent: 10,
                  color: dividerColor,
                ),
                Expanded(child: pair[1]),
              ] else
                const Expanded(child: SizedBox()),
            ],
          ),
        ),
      );
    }
    return StaggeredReveal(
      index: 2,
      child: AppCard(
        padding: EdgeInsets.zero,
        radius: AppRadius.xxl,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: AppSectionHeader(
                title: title,
                icon: (icon is IconData) ? icon : Icons.info_rounded,
                accent: AppColors.gold,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              child: Divider(
                height: 1,
                thickness: 1,
                color: AppColors.gold.withValues(alpha: 0.30),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rows,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cellLabel(String label, dynamic icon) {
    return Row(
      children: [
        compatIcon(
          icon,
          size: 12,
          color: _isDark ? AppColors.goldLight : AppColors.goldDark,
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary(_isDark),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  bool _isEmptyValue(String value) =>
      value.trim().isEmpty || value.trim() == '-';

  Widget _buildAmountDetailRow(String label, String value, dynamic icon) {
    if (_isEmptyValue(value.replaceAll('ج.م', ''))) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _cellLabel(label, icon),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: AmountText(
              value: value,
              size: 14,
              color: AppColors.text(_isDark),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    String label,
    String value,
    dynamic icon, {
    bool ltr = false,
  }) {
    if (_isEmptyValue(value)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _cellLabel(label, icon),
          const SizedBox(height: 4),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Directionality(
              textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
              child: Text(
                value,
                textAlign: TextAlign.start,
                style: TextStyle(
                  color: AppColors.text(_isDark),
                  fontSize: 13.5,
                  height: 1.35,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusRow(String label, String value, Color color) {
    if (_isEmptyValue(value)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _cellLabel(label, FontAwesomeIcons.circle),
          const SizedBox(height: 5),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: StatusBadge(label: value, color: color),
          ),
        ],
      ),
    );
  }

  /// ✅ كارد ملاحظات/توجيهات
  Widget _buildNotesCard({
    required String title,
    required dynamic icon,
    required Color color,
    required String text,
  }) {
    final theme = Theme.of(context);
    return AppCard(
      color: color.withValues(alpha: 0.06),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: title,
            icon: (icon is IconData) ? icon : Icons.notes_rounded,
            accent: color,
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.05),
              borderRadius: AppRadius.all(AppRadius.md),
            ),
            child: Text(
              text,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontSize: 14,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  //  🔧 دوال التنسيق
  // ══════════════════════════════════════

  String _getInitials(String name) {
    if (name.trim().isEmpty) return '?';
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.length >= 2
        ? name.substring(0, 2).toUpperCase()
        : name.toUpperCase();
  }

  static const _months = [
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

  DateTime? _parseDate(dynamic v) {
    if (v == null || '$v'.trim().isEmpty) return null;
    if (v is DateTime) return v;
    final raw = '$v'.trim();
    DateTime? dt = DateTime.tryParse(raw);
    if (dt == null) {
      for (final pattern in const [
        'M/d/yyyy h:mm:ss a',
        'M/d/yyyy h:mm a',
        'yyyy/MM/dd HH:mm:ss',
        'yyyy/MM/dd HH:mm',
        'd/M/yyyy HH:mm',
        'yyyy-MM-dd',
      ]) {
        try {
          dt = DateFormat(pattern).parseStrict(raw);
          break;
        } catch (_) {}
      }
    }
    return dt?.toLocal();
  }

  /// تاريخ عربي مقروء في سطر واحد (21 ديسمبر 2026 • 1:49 ص).
  String _fmtDate(dynamic v) {
    final local = _parseDate(v);
    if (local == null) return '$v'.trim();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'ص' : 'م';
    return '${local.day} ${_months[local.month - 1]} ${local.year} • $hour12:$minute $period';
  }

  /// تاريخ عربي قصير بدون وقت (21 ديسمبر 2026).
  String _fmtDateShort(dynamic v) {
    final local = _parseDate(v);
    if (local == null) return '$v'.trim();
    return '${local.day} ${_months[local.month - 1]} ${local.year}';
  }
}
