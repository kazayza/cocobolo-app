import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/crm_reports_service.dart';
import '../../services/design_tokens.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'crm_common.dart';

/// سجل التواصلات العام — مرآة /crm/interactions في الويب: مؤشرات
/// قابلة للنقر (الكل/اليوم/الأسبوع/تغيير مرحلة/بدون متابعة)،
/// وبحث موحّد الحروف العربية، وفلاتر موظف ومصدر وحالة ومرحلة
/// وفترة، وتصفح صفحات. التواصلات المستقبلية موسومة في آخر
/// الترتيب كما في الويب.
class CrmInteractionLogScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const CrmInteractionLogScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<CrmInteractionLogScreen> createState() =>
      _CrmInteractionLogScreenState();
}

class _CrmInteractionLogScreenState extends State<CrmInteractionLogScreen> {
  final CrmReportsService _service = CrmReportsService();
  final TextEditingController _search = TextEditingController();

  Map<String, dynamic>? _data;
  Map<String, dynamic> _options = {};
  bool _loading = true;
  String? _error;

  String _kpiFilter = 'all';
  int? _employeeId;
  int? _sourceId;
  int? _statusId;
  DateTime? _dateFrom;
  DateTime? _dateTo;
  int _page = 1;
  static const int _pageSize = 25;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _options = mMap(snapshot['options']);
      _loading = false;
    } else {
      _loadOptions();
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final data = await _service.getInteractionOptions();
      if (!mounted) return;
      setState(() => _options = mMap(data['options']));
    } catch (_) {
      // قوائم الفلاتر اختيارية العرض؛ فشلها لا يخفي السجل نفسه
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? from = _dateFrom;
    DateTime? to = _dateTo;
    if (_kpiFilter == 'today') {
      from = today;
      to = today;
    } else if (_kpiFilter == 'week') {
      from = today.subtract(const Duration(days: 7));
      to = today;
    }
    try {
      final data = await _service.getInteractionLog(
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
        employeeId: _employeeId,
        sourceId: _sourceId,
        statusId: _statusId,
        dateFrom: from == null ? null : mApiDate(from),
        dateTo: to == null ? null : mApiDate(to),
        stageChangesOnly: _kpiFilter == 'stagechange',
        noFollowUpOnly: _kpiFilter == 'nofollowup',
        page: _page,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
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
        _error = 'تعذر تحميل سجل التواصلات';
        _loading = false;
      });
    }
  }

  void _applyKpi(String filter) {
    setState(() {
      _kpiFilter = filter;
      _page = 1;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stats = mMap(_data?['stats']);
    final items = mList(_data?['items']);
    final total = mInt(_data?['totalCount']);
    final pages = total == 0 ? 1 : (total / _pageSize).ceil();
    return Scaffold(
      drawer: AppDrawer(
        userId: widget.userId,
        username: widget.username,
        currentRoute: 'frmInteractionsLog',
      ),
      appBar: mAppBar(context, title: 'سجل التواصلات', drawer: true),
      backgroundColor: AppColors.classicBg(isDark),
      body: crmStateBody(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              mAnchor(
                context,
                icon: Icons.forum_rounded,
                title: 'سجل التواصلات',
                subtitle:
                    'كل تواصلات العملاء: ${mInt(stats['totalInteractions'])} تواصل '
                    'مع ${mInt(stats['uniqueClients'])} عميل',
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _kpiTile(
                      context,
                      'all',
                      'الكل',
                      mInt(stats['totalInteractions']),
                      Icons.forum_rounded,
                    ),
                    _kpiTile(
                      context,
                      'today',
                      'اليوم',
                      mInt(stats['todayCount']),
                      Icons.today_rounded,
                    ),
                    _kpiTile(
                      context,
                      'week',
                      'الأسبوع',
                      mInt(stats['weekCount']),
                      Icons.calendar_view_week_rounded,
                    ),
                    _kpiTile(
                      context,
                      'stagechange',
                      'تغيير مرحلة',
                      mInt(stats['stageChanges']),
                      Icons.swap_horiz_rounded,
                    ),
                    _kpiTile(
                      context,
                      'nofollowup',
                      'بدون متابعة',
                      mInt(stats['noFollowUp']),
                      Icons.event_busy_rounded,
                    ),
                  ],
                ),
              ),
              if (mInt(stats['futureCount']) > 0) ...[
                const SizedBox(height: 8),
                Text(
                  'تنبيه: ${mInt(stats['futureCount'])} تواصل مؤرخ في المستقبل '
                  'ويظهر موسومًا في آخر الترتيب لمراجعته وتصحيحه',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicWarning(isDark),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              MSearchBar(
                controller: _search,
                hint: 'ابحث بالاسم أو الهاتف أو محتوى التواصل',
                onSearch: () {
                  _page = 1;
                  _load();
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _optionsDropdown(
                      label: 'الموظف',
                      options: mList(_options['employees']),
                      value: _employeeId,
                      onChanged: (id) {
                        setState(() {
                          _employeeId = id;
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _optionsDropdown(
                      label: 'المصدر',
                      options: mList(_options['sources']),
                      value: _sourceId,
                      onChanged: (id) {
                        setState(() {
                          _sourceId = id;
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _optionsDropdown(
                      label: 'حالة التواصل',
                      options: mList(_options['statuses']),
                      value: _statusId,
                      onChanged: (id) {
                        setState(() {
                          _statusId = id;
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MDateField(
                      label: 'من تاريخ',
                      value: _dateFrom,
                      hint: 'البداية',
                      clearable: true,
                      onChanged: (value) {
                        setState(() {
                          _dateFrom = value;
                          _kpiFilter = 'all';
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                const AppEmpty(
                  message: 'لا توجد تواصلات مطابقة',
                  icon: Icons.forum_rounded,
                )
              else
                for (final item in items) _interactionTile(context, item),
              if (pages > 1) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'الصفحة السابقة',
                      onPressed: _page > 1
                          ? () {
                              setState(() => _page--);
                              _load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    Text(
                      'صفحة $_page من $pages',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      tooltip: 'الصفحة التالية',
                      onPressed: _page < pages
                          ? () {
                              setState(() => _page++);
                              _load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _kpiTile(
    BuildContext context,
    String filter,
    String label,
    int count,
    IconData icon,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: SizedBox(
        width: 104,
        child: MStatTile(
          label: label,
          count: count,
          icon: icon,
          color: AppColors.classicGold(isDark),
          selected: _kpiFilter == filter,
          onTap: () => _applyKpi(filter),
        ),
      ),
    );
  }

  Widget _optionsDropdown({
    required String label,
    required List<Map<String, dynamic>> options,
    required int? value,
    required ValueChanged<int?> onChanged,
  }) {
    final names = ['الكل', for (final o in options) mStr(o['name'])];
    final selected = value == null
        ? 'الكل'
        : mStr(
            options.firstWhere(
              (o) => mInt(o['id']) == value,
              orElse: () => const {},
            )['name'],
            'الكل',
          );
    return MDropdown(
      label: label,
      value: selected,
      options: names,
      hint: 'الكل',
      onChanged: (name) {
        if (name == null || name == 'الكل') {
          onChanged(null);
          return;
        }
        final match = options.firstWhere(
          (o) => mStr(o['name']) == name,
          orElse: () => const {},
        );
        onChanged(mInt(match['id']) > 0 ? mInt(match['id']) : null);
      },
    );
  }

  Widget _interactionTile(BuildContext context, Map<String, dynamic> item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final stageBefore = mStr(
      item['stageBeforeNameAr'] ?? item['stageBeforeName'],
    );
    final stageAfter = mStr(item['stageAfterNameAr'] ?? item['stageAfterName']);
    final stageChanged =
        stageBefore.isNotEmpty &&
        stageAfter.isNotEmpty &&
        stageBefore != stageAfter;
    final clientName = mStr(item['clientName'], '—');
    final cells = <(String, String)>[
      if (mStr(item['statusNameAr'] ?? item['statusName']).isNotEmpty)
        ('حالة التواصل', mStr(item['statusNameAr'] ?? item['statusName'])),
      if (stageChanged)
        ('تغيير المرحلة', '$stageBefore ← $stageAfter')
      else if (stageAfter.isNotEmpty)
        ('المرحلة', stageAfter),
      if (mStr(item['sourceName']).isNotEmpty)
        ('المصدر', _platformOf(mStr(item['sourceName'])).label),
      if (mStr(item['employeeName']).isNotEmpty)
        ('الموظف', mStr(item['employeeName'])),
      (
        'المتابعة القادمة',
        item['nextFollowUpDate'] != null
            ? mDate(item['nextFollowUpDate'])
            : 'بدون متابعة قادمة',
      ),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          PositionedDirectional(
            start: 0,
            top: 0,
            bottom: 0,
            child: Container(
              width: 4,
              color: item['isFuture'] == true
                  ? AppColors.classicWarning(isDark)
                  : AppColors.classicGold(isDark),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 13, 14, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.classicInner(isDark),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Text(
                        clientName.characters.first,
                        style: textTheme.titleMedium?.copyWith(
                          color: AppColors.classicGold(isDark),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            clientName,
                            style: textTheme.titleSmall?.copyWith(
                              color: AppColors.classicText(isDark),
                              fontWeight: FontWeight.w800,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            mDateTimeText(item['interactionDate']),
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.classicText2(isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (item['isFuture'] == true) ...[
                      const SizedBox(width: 8),
                      StatusBadge(
                        label: 'مؤرخ في المستقبل',
                        color: AppColors.classicWarning(isDark),
                        icon: Icons.schedule_rounded,
                        small: true,
                      ),
                    ],
                  ],
                ),
                if (mStr(item['summary']).isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    mStr(item['summary']),
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      height: 1.55,
                    ),
                  ),
                ],
                if (mStr(item['notes']).isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    mStr(item['notes']),
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.classicText2(isDark),
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: 11),
                Divider(height: 1, color: AppColors.classicBorder(isDark)),
                const SizedBox(height: 10),
                _infoGrid(
                  context,
                  cells,
                  highlightLast: item['nextFollowUpDate'] != null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  ({FaIconData? fa, IconData icon, String label, Color color}) _platformOf(
    String raw,
  ) {
    var v = raw.trim().toLowerCase();
    v = v.replaceAll(RegExp(r'[\s\-_./]+'), '');
    v = v
        .replaceAll('إ', 'ا')
        .replaceAll('أ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه');
    bool isAny(List<String> ks) => ks.contains(v);
    bool has(List<String> ks) => ks.any(v.contains);
    if (isAny(['fb']) || has(['facebook', 'فيسبوك', 'meta', 'ميتا']))
      return (
        fa: FontAwesomeIcons.facebookF,
        icon: Icons.facebook,
        label: 'فيسبوك',
        color: const Color(0xFF1877F2),
      );
    if (isAny(['ig']) || has(['instagram', 'insta', 'انستجرام', 'انستا']))
      return (
        fa: FontAwesomeIcons.instagram,
        icon: Icons.camera_alt_rounded,
        label: 'إنستجرام',
        color: const Color(0xFFE1306C),
      );
    if (isAny(['wa']) || has(['whatsapp', 'واتساب', 'واتس']))
      return (
        fa: FontAwesomeIcons.whatsapp,
        icon: Icons.chat_rounded,
        label: 'واتساب',
        color: const Color(0xFF25D366),
      );
    if (isAny(['tt']) || has(['tiktok', 'تيكتوك']))
      return (
        fa: FontAwesomeIcons.tiktok,
        icon: Icons.music_note_rounded,
        label: 'تيك توك',
        color: const Color(0xFF111111),
      );
    if (has(['google', 'جوجل', 'قوقل']))
      return (
        fa: FontAwesomeIcons.google,
        icon: Icons.search_rounded,
        label: 'جوجل',
        color: const Color(0xFF4285F4),
      );
    if (has(['snapchat', 'snap', 'سناب']))
      return (
        fa: FontAwesomeIcons.snapchat,
        icon: Icons.camera_rounded,
        label: 'سناب شات',
        color: const Color(0xFFB7A600),
      );
    if (isAny(['tg']) || has(['telegram', 'تليجرام', 'تلغرام', 'تليغرام']))
      return (
        fa: FontAwesomeIcons.telegram,
        icon: Icons.send_rounded,
        label: 'تليجرام',
        color: const Color(0xFF229ED9),
      );
    if (isAny(['yt']) || has(['youtube', 'يوتيوب']))
      return (
        fa: FontAwesomeIcons.youtube,
        icon: Icons.play_circle_rounded,
        label: 'يوتيوب',
        color: const Color(0xFFFF0000),
      );
    if (isAny(['x', 'xcom']) || has(['twitter', 'تويتر']))
      return (
        fa: FontAwesomeIcons.xTwitter,
        icon: Icons.alternate_email_rounded,
        label: 'إكس',
        color: const Color(0xFF111111),
      );
    if (isAny(['web']) || has(['website', 'موقع']))
      return (
        fa: FontAwesomeIcons.globe,
        icon: Icons.language_rounded,
        label: 'الموقع الإلكتروني',
        color: AppColors.navy,
      );
    if (has(['manual', 'يدوي']))
      return (
        fa: null,
        icon: Icons.edit_note_rounded,
        label: 'إدخال يدوي',
        color: AppColors.navy,
      );
    if (has(['phone', 'call', 'اتصال', 'هاتف', 'مكالمه']))
      return (
        fa: null,
        icon: Icons.call_rounded,
        label: 'اتصال هاتفي',
        color: AppColors.navy,
      );
    return (
      fa: null,
      icon: Icons.public_rounded,
      label: raw.trim(),
      color: AppColors.navy,
    );
  }

  // لون المنصة مع مراعاة التباين: الأسود/الكحلي يتحول لعاجي في الداكن
  Color _platformColor(
    ({FaIconData? fa, IconData icon, String label, Color color}) pl,
    bool isDark,
  ) {
    if (!isDark) return pl.color;
    final lum = pl.color.computeLuminance();
    if (lum < 0.08) return const Color(0xFFF7F1E5);
    // ألوان متوسطة العتمة (ذهبي غامق/أزرق) تُفتَّح تدريجيًا داكنًا
    if (lum < 0.18) return Color.lerp(pl.color, Colors.white, 0.35)!;
    return pl.color;
  }

  /// حبر دلالي بدرجته الليلية على الأسطح الداكنة؛ الفاتح كما هو
  /// (عدا الذهبي الصريح يُعمَّق نهارًا ليُقرأ على العاجي).
  Color _leadInk(Color color, bool isDark) {
    if (color == AppColors.gold) return AppColors.classicGold(isDark);
    if (!isDark) return color;
    if (color == AppColors.info) return AppColors.classicInfo(true);
    if (color == AppColors.warning || color == AppStatus.overdue) {
      return AppColors.classicWarning(true);
    }
    if (color == AppColors.success || color == AppStatus.profit) {
      return AppColors.classicSuccess(true);
    }
    if (color == AppColors.error) return AppColors.classicError(true);
    if (color == AppColors.neutral) return AppColors.classicText2(true);
    if (color == AppStatus.editPending) return AppPalette.purple200;
    if (color == AppColors.navy || color == AppColors.goldDark) {
      return AppColors.goldLight;
    }
    return color;
  }

  // أيقونة المنصة داخل مربع ثابت العرض حتى تصطف مع بقية أيقونات الخلايا
  Widget _platformIcon(
    ({FaIconData? fa, IconData icon, String label, Color color}) pl,
    double size,
    bool isDark,
  ) {
    final c = _platformColor(pl, isDark);
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: pl.fa != null
            ? FaIcon(pl.fa, size: size * 0.92, color: c)
            : Icon(pl.icon, size: size, color: c),
      ),
    );
  }

  /// شبكة معلومات بعمودين: كل خلية عنوان صغير وقيمة، والفارغ مخفي.
  Widget _infoGrid(
    BuildContext context,
    List<(String, String)> cells, {
    bool highlightLast = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 2) {
      final pair = cells.skip(i).take(2).toList();
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < 2; j++) ...[
              if (j > 0) const SizedBox(width: 14),
              Expanded(
                child: j < pair.length
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pair[j].$1,
                            style: textTheme.labelSmall?.copyWith(
                              color: AppColors.classicText2(isDark),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (pair[j].$1 == 'المصدر') ...[
                                _platformIcon(
                                  _platformOf(pair[j].$2),
                                  18,
                                  isDark,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  pair[j].$2,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color:
                                        highlightLast &&
                                            i + j == cells.length - 1
                                        ? AppColors.classicWarning(isDark)
                                        : AppColors.classicText(isDark),
                                    fontWeight: FontWeight.w700,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
      if (i + 2 < cells.length) rows.add(const SizedBox(height: 9));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}
