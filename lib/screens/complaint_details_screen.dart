import 'dart:io';

import '../widgets/app_snackbar.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/complaint_model.dart';
import '../services/complaints_service.dart';
import '../services/permission_service.dart';
import 'maintenance/maintenance_create_screen.dart';
import 'maintenance/maintenance_order_detail_screen.dart';
import '../services/theme_service.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/design_tokens.dart';
import '../widgets/design_kit.dart';
import '../features/home/widgets/staggered_reveal.dart';
import 'add_complaint_screen.dart';
import 'escalate_complaint_screen.dart';
import '../core/auth/session_service.dart';

/// تفاصيل الشكوى — هوية «الكلاسي الهادئ»: رأس كحلي كامل متدرج،
/// خلفية عاجي، كروت أقسام بيضاء بشبكة موسومة عمودين (الفارغ مخفي)،
/// خط زمني للمتابعات، مرفقات شبكية، وشريط إجراءات سفلي ثابت بأسماء
/// ظاهرة تصغّر ولا تُقص. الخط من إعدادات المستخدم (لا عائلة مفروضة).
/// كل الحقول والتحققات والصلاحيات والوجهات ونداءات الخدمة كما كانت.
class ComplaintDetailsScreen extends StatefulWidget {
  final int complaintId;
  final int userId;
  final String username;

  const ComplaintDetailsScreen({
    super.key,
    required this.complaintId,
    required this.userId,
    required this.username,
  });

  @override
  State<ComplaintDetailsScreen> createState() => _ComplaintDetailsScreenState();
}

class _ComplaintDetailsScreenState extends State<ComplaintDetailsScreen> {
  bool _isLoading = true;
  ComplaintModel? _complaint;
  List<FollowUpModel> _followUps = [];
  List<ComplaintAttachmentModel> _attachments = [];
  bool _isUploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  // ===================================
  // تحميل البيانات
  // ===================================
  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final complaint = await ComplaintsService.getComplaintById(
        widget.complaintId,
      );
      if (complaint != null) {
        final results = await Future.wait([
          ComplaintsService.getFollowUps(widget.complaintId),
          ComplaintsService.getAttachments(widget.complaintId),
        ]);
        setState(() {
          _complaint = complaint;
          _followUps = results[0] as List<FollowUpModel>;
          _attachments = results[1] as List<ComplaintAttachmentModel>;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'الشكوى غير موجودة';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'فشل في تحميل البيانات';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService().isDarkMode;

    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      body: Column(
        children: [
          StaggeredReveal(index: 0, child: _buildHeader(isDark)),
          Expanded(
            child: _isLoading
                ? _buildLoading(isDark)
                : _error != null
                ? _buildError(isDark)
                : _buildBody(isDark),
          ),
        ],
      ),
      bottomNavigationBar: _complaint == null ? null : _buildBottomBar(isDark),
    );
  }

  // ===================================
  // الرأس الكحلي الكامل المتدرج
  // ===================================
  Widget _headerIconBtn(IconData icon, String tooltip, VoidCallback onTap) {
    return IconButton(
      tooltip: tooltip,
      onPressed: () {
        AppHaptics.tap();
        onTap();
      },
      style: IconButton.styleFrom(
        fixedSize: const Size(40, 40),
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        foregroundColor: const Color(0xFFF1EDE2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: AppColors.gold.withValues(alpha: 0.45)),
        ),
      ),
      icon: Icon(icon, size: 19),
    );
  }

  Widget _headerChip(IconData icon, String text) {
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
            Icon(icon, color: AppColors.goldLight, size: 13),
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

  String _initials(String? name) {
    final parts = (name ?? '').trim().split(RegExp(r'\s+'))
      ..removeWhere((p) => p.isEmpty);
    if (parts.isEmpty) return '؟';
    if (parts.length == 1) return String.fromCharCode(parts.first.runes.first);
    return '${String.fromCharCode(parts[0].runes.first)}${String.fromCharCode(parts[1].runes.first)}';
  }

  Widget _buildHeader(bool isDark) {
    final c = _complaint;
    final topPad = MediaQuery.of(context).padding.top;
    final phone = c?.phone?.trim() ?? '';
    final phone2 = c?.phone2?.trim() ?? '';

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
                  () => Navigator.pop(context),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'تفاصيل الشكوى',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: Color(0xFFF1EDE2),
                    ),
                  ),
                ),
                if (c != null)
                  _headerChip(Icons.tag_rounded, '${c.complaintId}'),
              ],
            ),
            if (c != null) ...[
              const SizedBox(height: 16),
              Text(
                c.subject,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.gold, width: 2.5),
                    ),
                    child: Center(
                      child: Text(
                        _initials(c.clientName),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.goldLight,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.clientName ?? 'غير محدد',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        if (phone.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                phone,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                  color: AppColors.goldLight,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (phone2.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                phone2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ),
                        ],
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusBadge(
                    label: c.statusText,
                    color: _getStatusColor(c.status, isDark),
                    filled: true,
                  ),
                  StatusBadge(
                    label: 'أولوية ${c.priorityText}',
                    color: _getPriorityColor(c.priority, isDark),
                    icon: Icons.flag_rounded,
                    filled: true,
                  ),
                  if ((c.complaintType ?? '').trim().isNotEmpty)
                    _headerChip(Icons.category_rounded, c.complaintType!),
                  _headerChip(
                    Icons.schedule_rounded,
                    'مفتوحة منذ ${c.daysOpen} يوم',
                  ),
                  if (c.complaintDate != null)
                    _headerChip(
                      Icons.calendar_today_rounded,
                      _formatDate(c.complaintDate),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLoading(bool isDark) {
    return const AppLoading(message: 'جاري تحميل البيانات...');
  }

  Widget _buildError(bool isDark) {
    return AppError(message: _error!, onRetry: _loadData);
  }

  // ===================================
  // Body
  // ===================================
  Widget _buildBody(bool isDark) {
    final c = _complaint!;
    var index = 1;
    Widget reveal(Widget child) =>
        StaggeredReveal(index: index++, child: child);

    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppColors.classicGold(isDark),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (c.status == 4 || c.status == 5) ...[
            reveal(_buildClosedBanner(isDark)),
            const SizedBox(height: 14),
          ],
          reveal(_buildClientCard(isDark)),
          const SizedBox(height: 14),
          reveal(_buildDetailsCard(isDark)),
          const SizedBox(height: 14),
          if (c.escalated) ...[
            reveal(_buildEscalationCard(isDark)),
            const SizedBox(height: 14),
          ],
          reveal(_buildAttachmentsSection(isDark)),
          const SizedBox(height: 14),
          reveal(_buildFollowUpsSection(isDark)),
        ],
      ),
    );
  }

  Widget _buildClosedBanner(bool isDark) {
    final solved = _complaint!.status == 4;
    final color = solved
        ? AppColors.classicSuccess(isDark)
        : AppColors.classicError(isDark);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            solved ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: color,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              solved ? 'تم حل الشكوى' : 'تم رفض الشكوى',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  // ===================================
  // شبكة المعلومات الموسومة (عمودان، الفارغ مخفي)
  // ===================================
  Widget _infoGrid(bool isDark, List<_Cell> cells) {
    final visible = cells.where((e) => e.value.trim().isNotEmpty).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final half = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final cell in visible)
              SizedBox(
                width: cell.wide ? constraints.maxWidth : half,
                child: _infoCell(isDark, cell),
              ),
          ],
        );
      },
    );
  }

  Widget _infoCell(bool isDark, _Cell cell) {
    final accent = cell.color ?? AppColors.classicGold(isDark);
    final valueStyle = TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w800,
      color: cell.color ?? AppColors.classicText(isDark),
      height: 1.35,
    );
    Widget value = Text(
      cell.value,
      maxLines: cell.wide ? 4 : 3,
      overflow: TextOverflow.ellipsis,
      style: valueStyle,
    );
    if (cell.ltr || cell.oneLine) {
      value = Align(
        alignment: AlignmentDirectional.centerStart,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: cell.ltr
              ? Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(cell.value, maxLines: 1, style: valueStyle),
                )
              : Text(cell.value, maxLines: 1, style: valueStyle),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark)
            .withValues(alpha: isDark ? 0.55 : 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(cell.icon, size: 14, color: accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  cell.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.classicText2(isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          value,
        ],
      ),
    );
  }

  Widget _sectionCard({
    required bool isDark,
    required String title,
    required IconData icon,
    required Color accent,
    Widget? trailing,
    required List<Widget> children,
  }) {
    return AppCard(
      color: AppColors.classicCard(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: title,
            icon: icon,
            accent: accent,
            trailing: trailing,
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _countChip(bool isDark, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }

  // ===================================
  // كارت بيانات العميل
  // ===================================
  Widget _buildClientCard(bool isDark) {
    final c = _complaint!;
    return _sectionCard(
      isDark: isDark,
      title: 'بيانات العميل',
      icon: Icons.person_rounded,
      accent: AppColors.classicGold(isDark),
      children: [
        _infoGrid(isDark, [
          _Cell(Icons.badge_rounded, 'الاسم', c.clientName ?? 'غير محدد'),
          _Cell(
            Icons.phone_rounded,
            'الهاتف',
            c.phone ?? 'غير محدد',
            ltr: (c.phone ?? '').trim().isNotEmpty,
          ),
          _Cell(Icons.phone_rounded, 'هاتف 2', c.phone2 ?? '', ltr: true),
          _Cell(
            Icons.location_on_rounded,
            'العنوان',
            c.address ?? '',
            wide: true,
          ),
        ]),
      ],
    );
  }

  // ===================================
  // كارت تفاصيل الشكوى
  // ===================================
  Widget _buildDetailsCard(bool isDark) {
    final c = _complaint!;
    return _sectionCard(
      isDark: isDark,
      title: 'تفاصيل الشكوى',
      icon: Icons.description_rounded,
      accent: AppColors.classicInfo(isDark),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.classicInner(isDark)
                .withValues(alpha: isDark ? 0.45 : 0.55),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: Text(
            c.details,
            style: TextStyle(
              fontSize: 14,
              color: AppColors.classicText(isDark),
              height: 1.8,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _infoGrid(isDark, [
          _Cell(
            Icons.category_rounded,
            'النوع',
            (c.complaintType ?? '').trim().isEmpty
                ? 'غير محدد'
                : c.complaintType!,
          ),
          _Cell(Icons.support_agent_rounded, 'المسؤول', c.assignedToName ?? ''),
          _Cell(
            Icons.phone_rounded,
            'هاتف المسؤول',
            c.assignedToPhone ?? '',
            ltr: true,
          ),
          _Cell(Icons.person_add_alt_1_rounded, 'أنشأها', c.createdBy ?? ''),
          _Cell(
            Icons.calendar_today_rounded,
            'تاريخ الشكوى',
            c.complaintDate == null ? '' : _formatDate(c.complaintDate),
            oneLine: true,
          ),
          _Cell(
            Icons.access_time_rounded,
            'تاريخ الإنشاء',
            c.createdAt == null ? '' : _formatDateTime(c.createdAt),
            oneLine: true,
          ),
          _Cell(Icons.timelapse_rounded, 'أيام الفتح', '${c.daysOpen} يوم'),
          _Cell(Icons.inventory_2_rounded, 'المنتج', c.productName ?? ''),
          _Cell(
            Icons.handshake_rounded,
            'منتج الفرصة',
            c.opportunityProduct ?? '',
          ),
          _Cell(
            Icons.tag_rounded,
            'رقم الفرصة',
            c.opportunityId == null ? '' : '${c.opportunityId}',
            ltr: true,
          ),
          _Cell(
            Icons.receipt_long_rounded,
            'رقم المعاملة',
            c.transactionId == null ? '' : '${c.transactionId}',
            ltr: true,
          ),
        ]),
        if (c.status == 4 && c.solution != null) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.classicSuccess(isDark).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.classicSuccess(isDark).withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.classicSuccess(isDark),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'الحل',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: AppColors.classicSuccess(isDark),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  c.solution!,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.classicText(isDark),
                    height: 1.8,
                  ),
                ),
                if (c.solvedDate != null) ...[
                  const SizedBox(height: 10),
                  _infoGrid(isDark, [
                    _Cell(
                      Icons.calendar_today_rounded,
                      'تاريخ الحل',
                      _formatDate(c.solvedDate),
                      oneLine: true,
                      color: AppColors.classicSuccess(isDark),
                    ),
                  ]),
                ],
              ],
            ),
          ),
        ],
        if (c.satisfactionLevel != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(
                Icons.star_rounded,
                size: 18,
                color: AppColors.classicWarning(isDark),
              ),
              const SizedBox(width: 6),
              Text(
                'رضا العميل',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText2(isDark),
                ),
              ),
              const SizedBox(width: 10),
              _starsRow(isDark, c.satisfactionLevel!),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _getSatisfactionText(c.satisfactionLevel!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: AppColors.classicWarning(isDark),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _starsRow(bool isDark, int level) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            i <= level ? Icons.star_rounded : Icons.star_border_rounded,
            size: 18,
            color: i <= level
                ? AppColors.classicWarning(isDark)
                : AppColors.classicHint(isDark),
          ),
      ],
    );
  }

  // ===================================
  // كارت التصعيد
  // ===================================
  Widget _buildEscalationCard(bool isDark) {
    final c = _complaint!;
    return _sectionCard(
      isDark: isDark,
      title: 'معلومات التصعيد',
      icon: Icons.arrow_upward_rounded,
      accent: AppStatus.editPending,
      children: [
        _infoGrid(isDark, [
          _Cell(
            Icons.person_rounded,
            'مصعدة إلى',
            c.escalatedToName ?? '',
            color: AppStatus.editPending,
          ),
          _Cell(
            Icons.person_outline_rounded,
            'بواسطة',
            c.escalatedByName ?? '',
          ),
          _Cell(
            Icons.access_time_rounded,
            'تاريخ التصعيد',
            c.escalatedAt == null ? '' : _formatDateTime(c.escalatedAt),
            oneLine: true,
          ),
          _Cell(
            Icons.notes_rounded,
            'السبب',
            c.escalationReason ?? '',
            wide: true,
          ),
        ]),
      ],
    );
  }

  // ===================================
  // قسم المرفقات (شبكة)
  // ===================================
  Widget _buildAttachmentsSection(bool isDark) {
    final accent = AppColors.classicInfo(isDark);
    return _sectionCard(
      isDark: isDark,
      title: 'المرفقات',
      icon: Icons.attach_file_rounded,
      accent: accent,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isUploading) ...[
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: accent),
            ),
            const SizedBox(width: 6),
            Text(
              'رفع...',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                color: accent,
              ),
            ),
            const SizedBox(width: 8),
          ],
          _countChip(isDark, _attachments.length, accent),
        ],
      ),
      children: [
        if (_attachments.isEmpty)
          _emptyState(isDark, Icons.note_add_outlined, 'لا توجد مرفقات')
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 520 ? 3 : 2;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  childAspectRatio: 1.25,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: _attachments.length,
                itemBuilder: (context, index) {
                  return _buildAttachmentCard(_attachments[index], isDark);
                },
              );
            },
          ),
      ],
    );
  }

  Widget _emptyState(bool isDark, IconData icon, String text) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Column(
          children: [
            Icon(icon, size: 44, color: AppColors.classicHint(isDark)),
            const SizedBox(height: 8),
            Text(text, style: TextStyle(color: AppColors.classicHint(isDark))),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentCard(ComplaintAttachmentModel att, bool isDark) {
    if (att.isImage) {
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          AppHaptics.tap();
          _openAttachment(att);
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.classicBorder(isDark)),
            color: Colors.black12,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                ComplaintsService.attachmentUrl(att.attachmentId),
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.classicGold(isDark),
                    ),
                  );
                },
                errorBuilder: (context, error, stack) {
                  return Container(
                    color: Colors.black12,
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: AppColors.classicHint(isDark),
                      size: 32,
                    ),
                  );
                },
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.65),
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              att.originalFileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              att.fileSizeFormatted,
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _deleteAttachment(att),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'حذف المرفق',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final (icon, color) = _docIcon(att.mimeType, isDark);
    final meta = [
      att.fileSizeFormatted,
      if ((att.uploadedByName ?? '').trim().isNotEmpty) att.uploadedByName!,
      if (att.uploadedAt != null) _formatDate(att.uploadedAt),
    ].join(' • ');
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        AppHaptics.tap();
        _openAttachment(att);
      },
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.classicBorder(isDark)),
          color: color.withValues(alpha: isDark ? 0.12 : 0.08),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 26),
                const Spacer(),
                IconButton(
                  onPressed: () => _openAttachment(att),
                  icon: Icon(
                    Icons.open_in_new_rounded,
                    color: AppColors.classicHint(isDark),
                    size: 16,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'فتح الملف',
                ),
                IconButton(
                  onPressed: () => _deleteAttachment(att),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.classicError(isDark),
                    size: 16,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'حذف المرفق',
                ),
              ],
            ),
            const Spacer(),
            Flexible(
              child: Text(
                att.originalFileName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: AppColors.classicHint(isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  (IconData, Color) _docIcon(String mime, bool isDark) {
    final m = mime.toLowerCase();
    if (m.contains('pdf')) {
      return (Icons.picture_as_pdf_rounded, AppColors.classicError(isDark));
    }
    if (m.contains('word') || m.contains('doc')) {
      return (Icons.description_rounded, AppColors.classicInfo(isDark));
    }
    if (m.contains('excel') || m.contains('sheet') || m.contains('xls')) {
      return (Icons.table_chart_rounded, AppColors.classicSuccess(isDark));
    }
    if (m.contains('powerpoint') || m.contains('ppt')) {
      return (Icons.slideshow_rounded, AppColors.classicWarning(isDark));
    }
    return (Icons.insert_drive_file_rounded, AppColors.classicHint(isDark));
  }

  // ===================================
  // قسم المتابعات (خط زمني)
  // ===================================
  Widget _buildFollowUpsSection(bool isDark) {
    final accent = AppColors.classicSuccess(isDark);
    return _sectionCard(
      isDark: isDark,
      title: 'المتابعات',
      icon: Icons.history_rounded,
      accent: accent,
      trailing: _countChip(isDark, _followUps.length, accent),
      children: [
        if (_followUps.isEmpty)
          _emptyState(
            isDark,
            Icons.history_toggle_off_rounded,
            'لا توجد متابعات بعد',
          )
        else
          Stack(
            children: [
              PositionedDirectional(
                start: 13,
                top: 8,
                bottom: 24,
                child: Container(
                  width: 2,
                  color: AppColors.classicGold(isDark).withValues(alpha: 0.35),
                ),
              ),
              Column(
                children: [
                  for (var i = 0; i < _followUps.length; i++) ...[
                    _buildFollowUpItem(_followUps[i], isDark),
                    if (i != _followUps.length - 1) const SizedBox(height: 18),
                  ],
                ],
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildFollowUpItem(FollowUpModel followUp, bool isDark) {
    final hasAction =
        followUp.actionTaken != null && followUp.actionTaken!.isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 28,
          child: Center(
            child: Container(
              width: 14,
              height: 14,
              margin: const EdgeInsets.only(top: 3),
              decoration: BoxDecoration(
                color: hasAction
                    ? AppColors.classicSuccess(isDark)
                    : AppColors.classicGold(isDark),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.classicCard(isDark),
                  width: 2.5,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.access_time_rounded,
                        size: 14,
                        color: AppColors.classicText2(isDark),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _formatDateTime(followUp.followUpDate),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.classicText2(isDark),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    followUp.followUpByName ?? 'غير محدد',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.classicGold(isDark),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                followUp.notes,
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.classicText(isDark),
                  height: 1.6,
                ),
              ),
              if (hasAction) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.classicInfo(isDark)
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.classicInfo(isDark)
                          .withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                        color: AppColors.classicInfo(isDark),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          followUp.actionTaken!,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.classicInfo(isDark),
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (followUp.nextFollowUpDate != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.event_rounded,
                      size: 14,
                      color: AppColors.classicWarning(isDark),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'المتابعة القادمة: ${_formatDate(followUp.nextFollowUpDate)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.classicWarning(isDark),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ===================================
  // شريط الإجراءات السفلي الثابت
  // شروط الظهور كما كانت حرفيًا:
  // - تغيير الحالة/الإسناد/التصعيد/الحل: فقط إن لم تكن محلولة (4)
  //   ولا مرفوضة (5)، والتصعيد معطّل وموسوم «مصعدة» إن صُعّدت،
  //   وصلاحية canEscalateComplaint تُفحص داخل شاشة التصعيد نفسها.
  // - تقييم الرضا المستقل: محلولة (4) ولا تقييم بعد.
  // - المتابعة/المرفق/التعديل/الحذف: دائمًا عند وجود الشكوى.
  // ===================================
  Widget _buildBottomBar(bool isDark) {
    final c = _complaint!;
    final open = c.status != 4 && c.status != 5;
    final actions = <_Action>[
      if (open) ...[
        _Action(
          Icons.swap_horiz_rounded,
          'تغيير الحالة',
          AppColors.classicInfo(isDark),
          _showChangeStatusSheet,
        ),
        _Action(
          Icons.person_add_alt_1_rounded,
          'إسناد',
          AppStatus.editPending,
          _showAssignSheet,
        ),
        _Action(
          Icons.arrow_upward_rounded,
          c.escalated ? 'مصعدة' : 'تصعيد',
          AppStatus.editPending,
          c.escalated ? null : _openEscalateScreen,
        ),
        _Action(
          Icons.check_circle_rounded,
          'حل الشكوى',
          AppColors.classicSuccess(isDark),
          _showSolveSheet,
          filled: true,
        ),
      ],
      // أمر صيانة من الشكوى: مرتبط بفاتورة بيع، ولمن يملك
      // إنشاء أوامر الصيانة — الخادم يرفض التكرار والشكوى
      // غير المرتبطة بفاتورة برسالة عربية
      if (c.transactionId != null &&
          PermissionService().canCreateMaintenanceOrder)
        _Action(
          Icons.build_circle_rounded,
          'أمر صيانة',
          AppColors.classicGold(isDark),
          _createMaintenanceOrder,
        ),
      if (c.status == 4 && c.satisfactionLevel == null)
        _Action(
          Icons.star_rounded,
          'تقييم رضا العميل',
          AppColors.classicWarning(isDark),
          _showRateSheet,
        ),
      _Action(
        Icons.add_comment_outlined,
        'متابعة',
        AppColors.classicSuccess(isDark),
        _showAddFollowUpSheet,
      ),
      _Action(
        Icons.attach_file_rounded,
        'مرفق',
        AppColors.classicInfo(isDark),
        _showAttachmentPicker,
      ),
      _Action(
        Icons.edit_rounded,
        'تعديل',
        AppColors.classicGold(isDark),
        _editComplaint,
      ),
      _Action(
        Icons.delete_outline_rounded,
        'حذف',
        AppColors.classicError(isDark),
        _deleteComplaint,
      ),
    ];

    final rows = <List<_Action>>[];
    for (var i = 0; i < actions.length; i += 4) {
      rows.add(
        actions.sublist(i, i + 4 > actions.length ? actions.length : i + 4),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        border: Border(
          top: BorderSide(color: AppColors.gold.withValues(alpha: 0.35)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              if (r > 0) const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < 4; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: i < rows[r].length
                          ? _bottomAction(isDark, rows[r][i])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bottomAction(bool isDark, _Action action) {
    final enabled = action.onTap != null;
    final fg = !enabled
        ? AppColors.classicHint(isDark)
        : action.filled
        ? Colors.white
        : action.color;
    return InkWell(
      onTap: enabled
          ? () {
              AppHaptics.tap();
              action.onTap!();
            }
          : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: !enabled
              ? AppColors.classicInner(isDark).withValues(alpha: 0.5)
              : action.filled
              ? action.color
              : action.color.withValues(alpha: isDark ? 0.16 : 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: enabled
                ? action.color.withValues(alpha: 0.35)
                : AppColors.classicBorder(isDark),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(action.icon, size: 20, color: fg),
            const SizedBox(height: 3),
            // الاسم ظاهر دائمًا: يصغّر ليناسب ولا يُقص أبدًا.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  action.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: fg,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===================================
  // هيكل الأوراق الموحد: عنوان + محتوى قابل للتمرير
  // + شريط حفظ ثابت فوق الكيبورد
  // ===================================
  Widget _sheetShell({
    required BuildContext sheetContext,
    required bool isDark,
    required String title,
    required IconData icon,
    required Color color,
    required Widget body,
    Widget? saveBar,
  }) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.92,
        ),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.classicHint(isDark),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: body,
              ),
            ),
            if (saveBar != null)
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: BoxDecoration(
                  color: AppColors.classicCard(isDark),
                  border: Border(
                    top: BorderSide(
                      color: AppColors.gold.withValues(alpha: 0.30),
                    ),
                  ),
                ),
                child: SafeArea(top: false, child: saveBar),
              ),
          ],
        ),
      ),
    );
  }

  Widget _saveButton({
    required String label,
    required IconData icon,
    required Color color,
    required Color foreground,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onPressed == null
            ? null
            : () {
                AppHaptics.tap();
                onPressed();
              },
        icon: Icon(icon, size: 20),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: foreground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    bool isDark, {
    String? label,
    String? hint,
    IconData? icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null
          ? null
          : Icon(icon, color: AppColors.classicText2(isDark), size: 20),
      labelStyle: TextStyle(color: AppColors.classicText2(isDark)),
      hintStyle: TextStyle(color: AppColors.classicHint(isDark)),
      filled: true,
      fillColor: AppColors.classicInner(isDark)
          .withValues(alpha: isDark ? 0.55 : 0.65),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.classicBorder(isDark)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.classicBorder(isDark)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.classicGold(isDark)),
      ),
    );
  }

  Widget _searchField(
    bool isDark,
    TextEditingController controller,
    String hint,
    ValueChanged<String> onChanged,
  ) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: TextStyle(color: AppColors.classicText(isDark)),
      decoration: _inputDecoration(
        isDark,
        hint: hint,
        icon: Icons.search_rounded,
      ),
    );
  }

  Widget _selectTile({
    required bool isDark,
    required bool selected,
    required Color color,
    required Widget leading,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        AppHaptics.selection();
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: isDark ? 0.18 : 0.10)
              : AppColors.classicInner(isDark)
                    .withValues(alpha: isDark ? 0.40 : 0.50),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.55)
                : AppColors.classicBorder(isDark),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.classicText2(isDark),
                      ),
                    ),
                ],
              ),
            ),
            if (selected) Icon(Icons.check_circle_rounded, color: color),
          ],
        ),
      ),
    );
  }

  // ===================================
  // اختيار المرفق (صورة من المعرض أو ملف)
  // ===================================
  Future<void> _showAttachmentPicker() async {
    final isDark = ThemeService().isDarkMode;
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _sheetShell(
        sheetContext: sheetContext,
        isDark: isDark,
        title: 'إضافة مرفق',
        icon: Icons.attach_file_rounded,
        color: AppColors.classicInfo(isDark),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _pickerOption(
                    isDark: isDark,
                    icon: Icons.photo_outlined,
                    color: AppColors.classicInfo(isDark),
                    label: 'صورة من المعرض',
                    onTap: () => Navigator.pop(sheetContext, 'image'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _pickerOption(
                    isDark: isDark,
                    icon: Icons.upload_file_rounded,
                    color: AppColors.classicWarning(isDark),
                    label: 'ملف (PDF / Word / Excel)',
                    onTap: () => Navigator.pop(sheetContext, 'file'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'الحد الأقصى للحجم: 10 ميجا',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.classicHint(isDark),
              ),
            ),
          ],
        ),
      ),
    );

    if (choice == 'image') {
      await _pickAndUploadImage();
    } else if (choice == 'file') {
      await _pickAndUploadFile();
    }
  }

  Widget _pickerOption({
    required bool isDark,
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        AppHaptics.tap();
        onTap();
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: color.withValues(alpha: 0.10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===================================
  // رفع صورة من المعرض
  // ===================================
  Future<void> _pickAndUploadImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      await _uploadAttachment(
        fileName: picked.name,
        bytes: bytes,
        mimeType: 'image/jpeg',
      );
    } catch (e) {
      _showSnack('فشل اختيار الصورة: $e', isError: true);
    }
  }

  // ===================================
  // رفع ملف (PDF / Word / Excel) — نفس صيغ بلازور
  // ===================================
  Future<void> _pickAndUploadFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'jpg',
          'jpeg',
          'png',
          'gif',
          'pdf',
          'doc',
          'docx',
          'xls',
          'xlsx',
        ],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;
      final bytes = file.bytes ?? await File(file.path!).readAsBytes();

      final mime = _mimeFromName(file.name);
      await _uploadAttachment(
        fileName: file.name,
        bytes: bytes,
        mimeType: mime,
      );
    } catch (e) {
      _showSnack('فشل اختيار الملف: $e', isError: true);
    }
  }

  String _mimeFromName(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.doc')) return 'application/msword';
    if (lower.endsWith('.docx')) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    if (lower.endsWith('.xls')) return 'application/vnd.ms-excel';
    if (lower.endsWith('.xlsx')) {
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    }
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'application/octet-stream';
  }

  // ===================================
  // التنفيذ الفعلي للرفع
  // ===================================
  Future<void> _uploadAttachment({
    required String fileName,
    required List<int> bytes,
    required String mimeType,
  }) async {
    if (bytes.length > 10 * 1024 * 1024) {
      _showSnack('الحجم يتجاوز 10 ميجا — المرفق لم يُرفع', isError: true);
      return;
    }

    setState(() => _isUploading = true);
    try {
      final id = await ComplaintsService.uploadAttachment(
        widget.complaintId,
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
        uploadedByUserId: widget.userId,
      );
      if (id != null) {
        final refreshed = await ComplaintsService.getAttachments(
          widget.complaintId,
        );
        if (mounted) {
          setState(() {
            _attachments = refreshed;
            _isUploading = false;
          });
          _showSnack('تم رفع المرفق بنجاح');
        }
      } else {
        if (mounted) setState(() => _isUploading = false);
        _showSnack('فشل رفع المرفق — تحقق من الصيغة والحجم', isError: true);
      }
    } catch (e) {
      if (mounted) setState(() => _isUploading = false);
      _showSnack('فشل رفع المرفق: $e', isError: true);
    }
  }

  // ===================================
  // فتح المرفق (صورة = عارض كامل / مستند = تحميل وفتح)
  // ===================================
  Future<void> _openAttachment(ComplaintAttachmentModel att) async {
    final url = ComplaintsService.attachmentUrl(att.attachmentId);

    if (att.isImage) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              _FullImageScreen(url: url, title: att.originalFileName),
        ),
      );
      return;
    }

    _showSnack('جاري تحميل الملف...');
    try {
      final dir = await getTemporaryDirectory();
      final ext = att.fileName.contains('.')
          ? att.fileName.substring(att.fileName.lastIndexOf('.'))
          : '';
      final filePath = '${dir.path}/complaint_${att.attachmentId}$ext';

      final file = File(filePath);
      if (await file.exists()) await file.delete();

      final client = HttpClient();
      final request = await client.getUrl(Uri.parse(url));
      if (SessionService.instance.hasToken) {
        request.headers.set(
          'Authorization',
          'Bearer ${SessionService.instance.accessToken}',
        );
      }
      final response = await request.close();
      final bytes = await consolidateHttpClientResponseBytes(response);
      await file.writeAsBytes(bytes);
      client.close();

      final result = await OpenFilex.open(filePath);
      if (result.type != ResultType.done) {
        final ok = await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.externalApplication,
        );
        if (!ok) {
          _showSnack('لا يوجد تطبيق لفتح هذا النوع من الملفات', isError: true);
        }
      }
    } catch (e) {
      _showSnack('فشل تحميل الملف: $e', isError: true);
    }
  }

  // ===================================
  // حذف مرفق (بتأكيد زي بلازور)
  // ===================================
  Future<void> _deleteAttachment(ComplaintAttachmentModel att) async {
    final isDark = ThemeService().isDarkMode;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.classicCard(isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'حذف المرفق؟',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: AppColors.classicText(isDark),
          ),
        ),
        content: Text(
          'هل تريد حذف «${att.originalFileName}»؟',
          style: TextStyle(color: AppColors.classicText(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'إلغاء',
              style: TextStyle(color: AppColors.classicHint(isDark)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'حذف',
              style: TextStyle(
                color: AppColors.classicError(isDark),
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final ok = await ComplaintsService.deleteAttachment(
      widget.complaintId,
      att.attachmentId,
    );
    if (ok) {
      final refreshed = await ComplaintsService.getAttachments(
        widget.complaintId,
      );
      if (mounted) {
        setState(() => _attachments = refreshed);
        _showSnack('تم حذف المرفق');
      }
    } else {
      _showSnack('فشل حذف المرفق', isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    AppSnackbar.show(
      context,
      msg,
      type: AppSnackbar.typeFor(isError ? AppColors.error : AppColors.success),
      backgroundColor: isError ? AppColors.error : AppColors.success,
    );
  }

  // ===================================
  // إضافة متابعة
  // ===================================
  void _showAddFollowUpSheet() {
    final notesController = TextEditingController();
    final actionController = TextEditingController();
    DateTime? nextFollowUpDate;
    final isDark = ThemeService().isDarkMode;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => _sheetShell(
          sheetContext: sheetContext,
          isDark: isDark,
          title: 'إضافة متابعة',
          icon: Icons.add_comment_outlined,
          color: AppColors.classicSuccess(isDark),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: notesController,
                maxLines: 3,
                style: TextStyle(color: AppColors.classicText(isDark)),
                decoration: _inputDecoration(
                  isDark,
                  label: 'ملاحظات المتابعة *',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: actionController,
                style: TextStyle(color: AppColors.classicText(isDark)),
                decoration: _inputDecoration(
                  isDark,
                  label: 'الإجراء المتخذ (اختياري)',
                ),
              ),
              const SizedBox(height: 14),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: sheetContext,
                    initialDate: DateTime.now().add(const Duration(days: 1)),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setSheetState(() => nextFollowUpDate = picked);
                  }
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.classicInner(isDark)
                        .withValues(alpha: isDark ? 0.55 : 0.65),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.classicBorder(isDark)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_rounded,
                        color: AppColors.classicText2(isDark),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          nextFollowUpDate != null
                              ? _formatDate(nextFollowUpDate)
                              : 'موعد المتابعة القادمة (اختياري)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: nextFollowUpDate != null
                                ? AppColors.classicText(isDark)
                                : AppColors.classicText2(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          saveBar: _saveButton(
            label: 'حفظ المتابعة',
            icon: Icons.check_rounded,
            color: AppColors.classicSuccess(isDark),
            foreground: Colors.white,
            onPressed: () async {
              if (notesController.text.isEmpty) {
                AppSnackbar.show(
                  sheetContext,
                  'يرجى إدخال ملاحظات المتابعة',
                  type: AppSnackType.error,
                );
                return;
              }

              try {
                await ComplaintsService.createFollowUp(
                  complaintId: widget.complaintId,
                  followUpBy: widget.userId,
                  notes: notesController.text,
                  actionTaken: actionController.text.isNotEmpty
                      ? actionController.text
                      : null,
                  nextFollowUpDate: nextFollowUpDate,
                );

                Navigator.pop(sheetContext);
                _loadData();

                AppSnackbar.show(
                  context,
                  'تم إضافة المتابعة بنجاح',
                  type: AppSnackType.success,
                );
              } catch (e) {
                AppSnackbar.show(
                  sheetContext,
                  'فشل في إضافة المتابعة',
                  type: AppSnackType.error,
                );
              }
            },
          ),
        ),
      ),
    );
  }

  // ===================================
  // تغيير الحالة
  // ===================================
  void _showChangeStatusSheet() {
    final isDark = ThemeService().isDarkMode;
    int selectedStatus = _complaint!.status;
    final searchController = TextEditingController();
    var query = '';

    final statuses = [
      {'id': 1, 'name': 'جديدة', 'color': AppColors.classicInfo(isDark)},
      {'id': 2, 'name': 'قيد الحل', 'color': AppColors.classicWarning(isDark)},
      {
        'id': 3,
        'name': 'انتظار العميل',
        'color': AppColors.classicWarning(isDark),
      },
      {'id': 4, 'name': 'محلولة', 'color': AppColors.classicSuccess(isDark)},
      {'id': 5, 'name': 'مرفوضة', 'color': AppColors.classicError(isDark)},
      {'id': 6, 'name': 'مصعدة', 'color': AppStatus.editPending},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final visible = statuses
              .where((s) => (s['name'] as String).contains(query.trim()))
              .toList();
          return _sheetShell(
            sheetContext: sheetContext,
            isDark: isDark,
            title: 'تغيير حالة الشكوى',
            icon: Icons.swap_horiz_rounded,
            color: AppColors.classicInfo(isDark),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _searchField(
                  isDark,
                  searchController,
                  'بحث عن حالة...',
                  (value) => setSheetState(() => query = value),
                ),
                const SizedBox(height: 12),
                if (visible.isEmpty)
                  _emptyState(
                    isDark,
                    Icons.search_rounded,
                    'لا نتائج مطابقة للبحث',
                  )
                else
                  for (final status in visible) ...[
                    _selectTile(
                      isDark: isDark,
                      selected: selectedStatus == status['id'],
                      color: status['color'] as Color,
                      leading: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: status['color'] as Color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      title: status['name'] as String,
                      onTap: () => setSheetState(
                        () => selectedStatus = status['id'] as int,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
            ),
            saveBar: _saveButton(
              label: 'حفظ',
              icon: Icons.check_rounded,
              color: AppColors.gold,
              foreground: AppColors.navy,
              onPressed: () async {
                try {
                  final ok = await ComplaintsService.changeStatus(
                    complaintId: widget.complaintId,
                    newStatus: selectedStatus,
                    updatedBy: widget.username,
                  );

                  Navigator.pop(sheetContext);
                  _loadData();

                  AppSnackbar.show(
                    context,
                    ok ? 'تم تغيير الحالة بنجاح' : 'فشل تغيير الحالة',
                    type: AppSnackType.success,
                  );
                } catch (e) {
                  AppSnackbar.show(
                    sheetContext,
                    'فشل في تغيير الحالة',
                    type: AppSnackType.error,
                  );
                }
              },
            ),
          );
        },
      ),
    );
  }

  // التصعيد — يفتح شاشة التصعيد الكاملة (اختيار موظف + سبب +
  // صلاحية canEscalateComplaint + نفس endpoint التصعيد)، وعند
  // النجاح تُعاد قراءة الشكوى لتظهر حالة «مصعدة» ومعلوماتها.
  Future<void> _openEscalateScreen() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            EscalateComplaintScreen(complaintId: widget.complaintId),
      ),
    );
    if (result == true && mounted) {
      await _loadData();
    }
  }

  // ===================================
  // إسناد الشكوى لموظف
  // ===================================
  void _showAssignSheet() {
    final isDark = ThemeService().isDarkMode;
    int? selectedEmpId;
    final searchController = TextEditingController();
    var query = '';
    // نفس النداء الأصلي، لكن مرة واحدة: البحث يعيد البناء ولا يعيد الجلب.
    final employeesFuture = ComplaintsService.getActiveEmployees();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => _sheetShell(
          sheetContext: sheetContext,
          isDark: isDark,
          title: 'إسناد الشكوى لموظف',
          icon: Icons.person_add_alt_1_rounded,
          color: AppStatus.editPending,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _complaint!.assignedToName != null
                    ? 'المسند حالياً: ${_complaint!.assignedToName}'
                    : 'غير مسندة حالياً',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.classicText2(isDark),
                ),
              ),
              const SizedBox(height: 12),
              _searchField(
                isDark,
                searchController,
                'بحث عن موظف...',
                (value) => setSheetState(() => query = value),
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: employeesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final emps = snapshot.data ?? [];
                  if (emps.isEmpty) {
                    return Text(
                      'لا يوجد موظفون نشطون',
                      style: TextStyle(color: AppColors.classicText2(isDark)),
                    );
                  }
                  final visible = emps.where((emp) {
                    final name = emp['FullName']?.toString() ?? 'موظف';
                    return name.contains(query.trim());
                  }).toList();
                  if (visible.isEmpty) {
                    return _emptyState(
                      isDark,
                      Icons.search_rounded,
                      'لا نتائج مطابقة للبحث',
                    );
                  }
                  return Column(
                    children: [
                      for (final emp in visible) ...[
                        Builder(
                          builder: (context) {
                            final id =
                                (emp['EmployeeId'] ?? emp['EmployeeID'] ?? 0)
                                    as int;
                            final name = emp['FullName']?.toString() ?? 'موظف';
                            return _selectTile(
                              isDark: isDark,
                              selected: selectedEmpId == id,
                              color: AppStatus.editPending,
                              leading: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: AppStatus.editPending.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.person_rounded,
                                  color: AppStatus.editPending,
                                  size: 20,
                                ),
                              ),
                              title: name,
                              onTap: () =>
                                  setSheetState(() => selectedEmpId = id),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
          saveBar: _saveButton(
            label: 'تأكيد الإسناد',
            icon: Icons.check_rounded,
            color: AppStatus.editPending,
            foreground: Colors.white,
            onPressed: selectedEmpId == null
                ? null
                : () async {
                    final ok = await ComplaintsService.assignComplaint(
                      complaintId: _complaint!.complaintId,
                      assignedTo: selectedEmpId,
                      updatedBy: widget.username,
                    );
                    if (!sheetContext.mounted) return;
                    Navigator.pop(sheetContext);
                    AppSnackbar.show(
                      context,
                      ok ? 'تم إسناد الشكوى بنجاح' : 'فشل الإسناد',
                      type: AppSnackbar.typeFor(
                        ok ? AppColors.success : AppColors.error,
                      ),
                      backgroundColor: ok ? AppColors.success : AppColors.error,
                    );
                    if (ok) _loadData();
                  },
          ),
        ),
      ),
    );
  }

  // مستويات الرضا: نفس المعرفات والأسماء والألوان، والوجوه نجوم.
  List<Map<String, dynamic>> _satisfactionLevels(bool isDark) => [
    {'id': 1, 'name': 'غير راضي', 'color': AppColors.classicError(isDark)},
    {'id': 2, 'name': 'راضي جزئياً', 'color': AppColors.classicWarning(isDark)},
    {'id': 3, 'name': 'متوسط', 'color': AppColors.classicWarning(isDark)},
    {'id': 4, 'name': 'راضي', 'color': Colors.lightGreen},
    {'id': 5, 'name': 'راضي جداً', 'color': AppColors.classicSuccess(isDark)},
  ];

  Widget _satisfactionSelector(
    bool isDark,
    int selected,
    ValueChanged<int> onSelect,
  ) {
    final levels = _satisfactionLevels(isDark);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final level in levels)
          Expanded(
            child: InkWell(
              onTap: () {
                AppHaptics.selection();
                onSelect(level['id'] as int);
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: selected == level['id']
                            ? (level['color'] as Color).withValues(alpha: 0.18)
                            : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected == level['id']
                              ? level['color'] as Color
                              : AppColors.classicBorder(isDark),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        (level['id'] as int) <= selected
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        size: 26,
                        color: selected == level['id']
                            ? level['color'] as Color
                            : AppColors.classicHint(isDark),
                      ),
                    ),
                    const SizedBox(height: 5),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        level['name'] as String,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: selected == level['id']
                              ? FontWeight.w900
                              : FontWeight.w700,
                          color: selected == level['id']
                              ? level['color'] as Color
                              : AppColors.classicText2(isDark),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ===================================
  // تقييم رضا العميل (مستقل)
  // ===================================
  void _showRateSheet() {
    final isDark = ThemeService().isDarkMode;
    int selected = 3;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => _sheetShell(
          sheetContext: sheetContext,
          isDark: isDark,
          title: 'تقييم رضا العميل',
          icon: Icons.star_rounded,
          color: AppColors.classicWarning(isDark),
          body: _satisfactionSelector(
            isDark,
            selected,
            (id) => setSheetState(() => selected = id),
          ),
          saveBar: _saveButton(
            label: 'تأكيد التقييم',
            icon: Icons.star_rounded,
            color: AppColors.classicWarning(isDark),
            foreground: Colors.black,
            onPressed: () async {
              final ok = await ComplaintsService.rateComplaint(
                complaintId: _complaint!.complaintId,
                satisfactionLevel: selected,
                updatedBy: widget.username,
              );
              if (!sheetContext.mounted) return;
              Navigator.pop(sheetContext);
              AppSnackbar.show(
                context,
                ok ? 'تم تسجيل التقييم بنجاح' : 'فشل تسجيل التقييم',
                type: AppSnackbar.typeFor(
                  ok ? AppColors.success : AppColors.error,
                ),
                backgroundColor: ok ? AppColors.success : AppColors.error,
              );
              if (ok) _loadData();
            },
          ),
        ),
      ),
    );
  }

  // ===================================
  // حل الشكوى (مع تقييم الرضا — المنطق كما هو حرفيًا)
  // ===================================
  void _showSolveSheet() {
    final isDark = ThemeService().isDarkMode;
    final solutionController = TextEditingController();
    int selectedSatisfaction = 3; // افتراضي: متوسط

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => _sheetShell(
          sheetContext: sheetContext,
          isDark: isDark,
          title: 'حل الشكوى',
          icon: Icons.check_circle_rounded,
          color: AppColors.classicSuccess(isDark),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'الحل *',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: solutionController,
                maxLines: 4,
                style: TextStyle(color: AppColors.classicText(isDark)),
                decoration: _inputDecoration(
                  isDark,
                  hint: 'اكتب الحل الذي تم تقديمه للعميل...',
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'تقييم رضا العميل',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(height: 10),
              _satisfactionSelector(
                isDark,
                selectedSatisfaction,
                (id) => setSheetState(() => selectedSatisfaction = id),
              ),
            ],
          ),
          saveBar: _saveButton(
            label: 'حفظ وإغلاق الشكوى',
            icon: Icons.check_rounded,
            color: AppColors.classicSuccess(isDark),
            foreground: Colors.white,
            onPressed: () async {
              if (solutionController.text.trim().isEmpty) {
                AppSnackbar.show(
                  sheetContext,
                  'يرجى كتابة الحل',
                  type: AppSnackType.error,
                );
                return;
              }

              try {
                // تغيير الحالة للمحلولة + الحل
                final ok = await ComplaintsService.changeStatus(
                  complaintId: widget.complaintId,
                  newStatus: 4,
                  solution: solutionController.text.trim(),
                  updatedBy: widget.username,
                );
                // تسجيل التقييم لو مختلف عن الافتراضي
                if (ok && selectedSatisfaction != 3) {
                  await ComplaintsService.rateComplaint(
                    complaintId: widget.complaintId,
                    satisfactionLevel: selectedSatisfaction,
                    updatedBy: widget.username,
                  );
                }

                Navigator.pop(sheetContext);
                _loadData();

                AppSnackbar.show(
                  context,
                  ok ? 'تم حل الشكوى بنجاح' : 'فشل في حفظ الحل',
                  type: AppSnackbar.typeFor(
                    ok ? AppColors.success : AppColors.error,
                  ),
                  backgroundColor: ok ? AppColors.success : AppColors.error,
                );
              } catch (e) {
                AppSnackbar.show(
                  sheetContext,
                  'فشل في حفظ الحل',
                  type: AppSnackType.error,
                );
              }
            },
          ),
        ),
      ),
    );
  }

  // ===================================
  // تعديل / حذف الشكوى
  // ===================================
  Future<void> _createMaintenanceOrder() async {
    final c = _complaint;
    if (c == null) return;
    final createdId = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => MaintenanceCreateScreen(
          userId: widget.userId,
          username: widget.username,
          complaintId: c.complaintId,
          complaintSubject: c.subject,
          complaintClientName: c.clientName,
        ),
      ),
    );
    if (!mounted || createdId == null || createdId <= 0) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MaintenanceOrderDetailScreen(
          maintenanceId: createdId,
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
  }

  void _editComplaint() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddComplaintScreen(
          userId: widget.userId,
          username: widget.username,
          complaint: _complaint,
        ),
      ),
    );
    if (result == true) {
      _loadData();
    }
  }

  void _deleteComplaint() {
    final isDark = ThemeService().isDarkMode;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.classicCard(isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: AppColors.classicError(isDark),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'حذف الشكوى',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: AppColors.classicText(isDark),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'هل أنت متأكد من حذف هذه الشكوى؟',
          style: TextStyle(color: AppColors.classicText(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              'إلغاء',
              style: TextStyle(color: AppColors.classicText2(isDark)),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await ComplaintsService.deleteComplaint(widget.complaintId);
                Navigator.pop(dialogContext); // Close dialog
                Navigator.pop(context, true); // Return to list

                AppSnackbar.show(
                  context,
                  'تم حذف الشكوى بنجاح',
                  type: AppSnackType.success,
                );
              } catch (e) {
                Navigator.pop(dialogContext);
                AppSnackbar.show(
                  context,
                  'فشل في حذف الشكوى',
                  type: AppSnackType.error,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.classicError(isDark),
              foregroundColor: Colors.white,
            ),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
  }

  // ===================================
  // Helpers
  // ===================================
  Color _getStatusColor(int status, bool isDark) {
    switch (status) {
      case 1:
        return AppColors.classicInfo(isDark);
      case 2:
        return AppColors.classicWarning(isDark);
      case 3:
        return AppColors.classicWarning(isDark);
      case 4:
        return AppColors.classicSuccess(isDark);
      case 5:
        return AppColors.classicError(isDark);
      case 6:
        return AppStatus.editPending;
      default:
        return AppColors.neutral;
    }
  }

  Color _getPriorityColor(int priority, bool isDark) {
    switch (priority) {
      case 1:
        return AppColors.classicError(isDark);
      case 2:
        return AppColors.classicWarning(isDark);
      case 3:
        return AppStatus.overdue;
      case 4:
        return AppColors.classicSuccess(isDark);
      default:
        return AppColors.neutral;
    }
  }

  static const _arabicMonths = [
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

  /// تاريخ عربي في سطر واحد: «22 ديسمبر 2026».
  String _formatDate(DateTime? date) {
    if (date == null) return '-';
    return '${date.day} ${_arabicMonths[date.month - 1]} ${date.year}';
  }

  /// تاريخ ووقت عربي في سطر واحد: «22 ديسمبر 2026 • 5:24 م».
  String _formatDateTime(DateTime? date) {
    if (date == null) return '-';
    final hour12 = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final period = date.hour < 12 ? 'ص' : 'م';
    final minute = date.minute.toString().padLeft(2, '0');
    return '${_formatDate(date)} • $hour12:$minute $period';
  }

  String _getSatisfactionText(int level) {
    switch (level) {
      case 1:
        return 'غير راضي';
      case 2:
        return 'راضي جزئياً';
      case 3:
        return 'متوسط';
      case 4:
        return 'راضي';
      case 5:
        return 'راضي جداً';
      default:
        return 'غير محدد';
    }
  }
}

/// خلية شبكة معلومات موسومة.
class _Cell {
  final IconData icon;
  final String label;
  final String value;
  final bool ltr;
  final bool oneLine;
  final bool wide;
  final Color? color;

  const _Cell(
    this.icon,
    this.label,
    this.value, {
    this.ltr = false,
    this.oneLine = false,
    this.wide = false,
    this.color,
  });
}

/// إجراء في الشريط السفلي الثابت.
class _Action {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool filled;

  const _Action(
    this.icon,
    this.label,
    this.color,
    this.onTap, {
    this.filled = false,
  });
}

// ===================================
// عارض الصورة بملء الشاشة
// ===================================
class _FullImageScreen extends StatelessWidget {
  final String url;
  final String title;

  const _FullImageScreen({required this.url, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_new_rounded, color: Colors.white),
            tooltip: 'فتح في المتصفح',
            onPressed: () async {
              try {
                await launchUrl(
                  Uri.parse(url),
                  mode: LaunchMode.externalApplication,
                );
              } catch (_) {}
            },
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.network(
            url,
            headers: SessionService.instance.hasToken
                ? {
                    'Authorization':
                        'Bearer ${SessionService.instance.accessToken}',
                  }
                : null,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            },
            errorBuilder: (context, error, stack) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 64,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'تعذر تحميل الصورة',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
