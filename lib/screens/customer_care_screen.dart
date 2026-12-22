import '../widgets/app_snackbar.dart';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/customer_care_service.dart';
import '../services/theme_service.dart';
import '../widgets/design_kit.dart';
import 'client_card_screen.dart';
import 'complaint_details_screen.dart';
import 'customer_care_history_screen.dart';
import 'invoice/invoice_details_screen.dart';

import '../widgets/app_drawer.dart';

/// خدمة العملاء — هيدر كحلي مدمج وبلاطات طوابير متساوية هي الفلتر،
/// وكروت كل البيانات في شبكة موسومة (الفارغ مخفي) وصف إجراءات متساوٍ.
/// بلا خط مفروض: عائلة الخط وحجمه من إعدادات أحمد (الثيم).
class CustomerCareScreen extends StatefulWidget {
  final int userId;
  final String username;
  final String? initialKind;

  const CustomerCareScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialKind,
  });

  @override
  State<CustomerCareScreen> createState() => _CustomerCareScreenState();
}

class _CustomerCareScreenState extends State<CustomerCareScreen> {
  final CustomerCareService _service = CustomerCareService();
  Map<String, dynamic> _kpis = <String, dynamic>{};
  Map<String, dynamic> _capabilities = <String, dynamic>{};
  List<Map<String, dynamic>> _visits = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _deliveries = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _salesInvoices = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _complaints = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _callbacks = <Map<String, dynamic>>[];
  bool _loading = true;
  bool _busy = false;
  bool _includeContacted = false;
  String? _error;
  String _tab = 'visits';
  DateTime? _from;
  DateTime? _to;

  bool get _isDark => ThemeService().isDarkMode;
  bool _can(String key) => _capabilities[key] == true;
  bool get _hasFilters => _from != null || _to != null || _includeContacted;

  static const Map<String, String> _kindNames = <String, String>{
    'Visit': 'زيارات المعرض',
    'Delivery': 'بعد التسليم',
    'SalesInvoice': 'قبل التسليم',
    'ComplaintFollowUp': 'متابعة الشكاوى',
  };

  static const Map<String, String> _outcomeNames = <String, String>{
    'Positive': 'إيجابي وراضٍ',
    'Neutral': 'محايد',
    'Negative': 'سلبي أو مستاء',
    'NoAnswer': 'لم يرد',
    'NotInterested': 'غير مهتم',
    'CallbackLater': 'تواصل لاحقًا',
  };

  @override
  void initState() {
    super.initState();
    _tab = switch (widget.initialKind) {
      'Delivery' => 'deliveries',
      'SalesInvoice' => 'salesInvoices',
      'ComplaintFollowUp' => 'complaints',
      'CallbackLater' => 'callbacks',
      _ => 'visits',
    };
    _load();
  }

  Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  List<Map<String, dynamic>> _list(dynamic value) {
    if (value is! List) return <Map<String, dynamic>>[];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  int _int(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  double _num(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? 0;
  }

  String _field(dynamic value) {
    final s = '${value ?? ''}'.trim();
    return (s.isEmpty || s == 'null') ? '' : s;
  }

  List<Map<String, dynamic>> get _rows => switch (_tab) {
    'deliveries' => _deliveries,
    'salesInvoices' => _salesInvoices,
    'complaints' => _complaints,
    'callbacks' => _callbacks,
    _ => _visits,
  };

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getDashboard(
        dateFrom: _from,
        dateTo: _to,
        includeContacted: _includeContacted,
      );
      if (!mounted) return;
      setState(() {
        _kpis = _map(data['kpis']);
        _capabilities = _map(data['capabilities']);
        _visits = _list(data['visits']);
        _deliveries = _list(data['deliveries']);
        _salesInvoices = _list(data['salesInvoices']);
        _complaints = _list(data['complaints']);
        _callbacks = _list(data['callbacks']);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _pickDate(bool from) async {
    final value = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (value == null) return;
    setState(() {
      if (from) {
        _from = value;
      } else {
        _to = value;
      }
    });
    await _load();
  }

  void _clearFilters() {
    AppHaptics.tap();
    setState(() {
      _from = null;
      _to = null;
      _includeContacted = false;
    });
    _load();
  }

  // ═══════════ ورقة الفلاتر: الفترة + إظهار المتواصل معهم ═══════════
  Future<void> _openFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.classicCard(_isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, setSheetState) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _sheetHandle(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      color: AppColors.classicGold(_isDark),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'فلاتر خدمة العملاء',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.classicText(_isDark),
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (_from != null || _to != null)
                      TextButton.icon(
                        onPressed: () {
                          AppHaptics.tap();
                          setState(() {
                            _from = null;
                            _to = null;
                          });
                          setSheetState(() {});
                          _load();
                        },
                        icon: const Icon(
                          Icons.filter_alt_off_rounded,
                          size: 18,
                        ),
                        label: const Text(
                          'مسح الفترة',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'الفترة',
                    style: TextStyle(
                      color: AppColors.classicText(_isDark),
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _dateButton('من', _from, () async {
                        await _pickDate(true);
                        setSheetState(() {});
                      }),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _dateButton('إلى', _to, () async {
                        await _pickDate(false);
                        setSheetState(() {});
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Material(
                  color: AppColors.classicInner(_isDark),
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: SwitchListTile.adaptive(
                    value: _includeContacted,
                    title: Text(
                      'إظهار الحالات التي تم التواصل معها',
                      style: TextStyle(
                        color: AppColors.classicText(_isDark),
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    activeTrackColor: AppColors.gold,
                    onChanged: (value) {
                      AppHaptics.selection();
                      setState(() => _includeContacted = value);
                      setSheetState(() {});
                      _load();
                    },
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      AppHaptics.tap();
                      Navigator.pop(sheetContext);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'تم',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sheetHandle() => Container(
    width: 48,
    height: 4,
    decoration: BoxDecoration(
      color: AppColors.classicBorder(_isDark),
      borderRadius: BorderRadius.circular(4),
    ),
  );

  Widget _dateButton(String label, DateTime? date, VoidCallback onTap) =>
      OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.calendar_month_rounded, size: 18),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            date == null ? label : '$label: ${_dateAr(date)}',
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: _isDark ? Colors.white : AppColors.navy,
          side: BorderSide(color: AppColors.classicBorder(_isDark)),
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );

  // ═══════════ تسجيل نتيجة التواصل (المنطق والجسم كما هما) ═══════════
  Future<void> _log(Map<String, dynamic> row) async {
    if (!_can('canLog')) return;
    String outcome = '';
    String channel = '${row['Channel'] ?? 'اتصال'}';
    if (!const <String>['اتصال', 'واتساب', 'إيميل'].contains(channel)) {
      channel = 'اتصال';
    }
    int satisfaction = _int(row['Satisfaction']);
    final notes = TextEditingController();
    final employeeNotes = TextEditingController();
    DateTime? nextCallDate = DateTime.now().add(const Duration(days: 1));
    bool skipped = false;

    final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.classicCard(_isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, setSheetState) {
          final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.92;
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 0),
                  child: Column(
                    children: [
                      _sheetHandle(),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppColors.gold.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              Icons.support_agent_rounded,
                              color: AppColors.classicGold(_isDark),
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${row['ClientName'] ?? 'عميل'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.classicText(_isDark),
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  '${row['Title'] ?? _kindName('${row['Kind']}')}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.classicText2(_isDark),
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      18,
                      16,
                      18,
                      12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle('نتيجة التواصل *'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _outcomeNames.entries.map((entry) {
                            final selected = outcome == entry.key;
                            final color = _outcomeColor(entry.key);
                            return InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () {
                                AppHaptics.selection();
                                setSheetState(() {
                                  outcome = entry.key;
                                  if (outcome != 'CallbackLater') {
                                    nextCallDate = null;
                                  }
                                });
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                constraints: const BoxConstraints(
                                  minHeight: 44,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? color
                                      : AppColors.classicInner(_isDark),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: selected
                                        ? color
                                        : AppColors.classicBorder(_isDark),
                                    width: selected ? 1.4 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _outcomeIcon(entry.key),
                                      size: 17,
                                      color: selected ? Colors.white : color,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      entry.value,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: selected
                                            ? FontWeight.w900
                                            : FontWeight.w700,
                                        color: selected
                                            ? Colors.white
                                            : AppColors.classicText(_isDark),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 18),
                        _sectionTitle('قناة التواصل'),
                        const SizedBox(height: 8),
                        Row(
                          children: const <String>['اتصال', 'واتساب', 'إيميل']
                              .map((value) {
                                final selected = channel == value;
                                return Expanded(
                                  child: Padding(
                                    padding: EdgeInsetsDirectional.only(
                                      end: value == 'إيميل' ? 0 : 8,
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () {
                                        AppHaptics.selection();
                                        setSheetState(() => channel = value);
                                      },
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 200,
                                        ),
                                        constraints: const BoxConstraints(
                                          minHeight: 48,
                                        ),
                                        alignment: Alignment.center,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? (_isDark
                                                    ? AppColors.gold.withValues(
                                                        alpha: 0.22,
                                                      )
                                                    : AppColors.navy)
                                              : AppColors.classicInner(_isDark),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: selected
                                                ? (_isDark
                                                      ? AppColors.gold
                                                      : AppColors.navy)
                                                : AppColors.classicBorder(
                                                    _isDark,
                                                  ),
                                          ),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            value,
                                            maxLines: 1,
                                            softWrap: false,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: selected
                                                  ? FontWeight.w900
                                                  : FontWeight.w700,
                                              color: selected
                                                  ? (_isDark
                                                        ? AppColors.goldLight
                                                        : Colors.white)
                                                  : AppColors.classicText(
                                                      _isDark,
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              })
                              .toList(),
                        ),
                        const SizedBox(height: 18),
                        _sectionTitle('تقييم الرضا'),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.classicInner(_isDark),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              ...List.generate(5, (index) {
                                final value = index + 1;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () {
                                    AppHaptics.selection();
                                    setSheetState(() => satisfaction = value);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      value <= satisfaction
                                          ? Icons.star_rounded
                                          : Icons.star_border_rounded,
                                      color: AppColors.classicWarning(_isDark),
                                      size: 34,
                                    ),
                                  ),
                                );
                              }),
                              const SizedBox(width: 8),
                              Text(
                                satisfaction > 0 ? '$satisfaction/5' : '—/5',
                                style: TextStyle(
                                  color: AppColors.classicText(_isDark),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (outcome == 'CallbackLater') ...[
                          const SizedBox(height: 18),
                          _sectionTitle('موعد التواصل القادم'),
                          const SizedBox(height: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () async {
                              AppHaptics.tap();
                              final date = await showDatePicker(
                                context: sheetContext,
                                initialDate:
                                    nextCallDate ??
                                    DateTime.now().add(const Duration(days: 1)),
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 365),
                                ),
                              );
                              if (date != null) {
                                setSheetState(() => nextCallDate = date);
                              }
                            },
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 56),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.classicInner(_isDark),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.classicBorder(_isDark),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.event_repeat_rounded,
                                    color: AppColors.classicGold(_isDark),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _dateAr(nextCallDate),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppColors.classicText(_isDark),
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.edit_calendar_rounded,
                                    color: AppColors.classicText2(_isDark),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        _sectionTitle('الملاحظات'),
                        const SizedBox(height: 8),
                        TextField(
                          controller: notes,
                          maxLines: 3,
                          style: TextStyle(
                            color: AppColors.classicText(_isDark),
                            fontSize: 14,
                          ),
                          decoration: _fieldDecoration('ملاحظات العميل'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: employeeNotes,
                          maxLines: 2,
                          style: TextStyle(
                            color: AppColors.classicText(_isDark),
                            fontSize: 14,
                          ),
                          decoration: _fieldDecoration('انطباع الموظف الداخلي'),
                        ),
                        const SizedBox(height: 12),
                        Material(
                          color: AppColors.classicInner(_isDark),
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: CheckboxListTile(
                            value: skipped,
                            title: Text(
                              'إسقاط هذه المتابعة مؤقتًا',
                              style: TextStyle(
                                color: AppColors.classicText(_isDark),
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            activeColor: AppColors.classicError(_isDark),
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: (value) {
                              AppHaptics.selection();
                              setSheetState(() => skipped = value == true);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // شريط حفظ ثابت فوق الكيبورد
                Container(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    18,
                    12,
                    18,
                    MediaQuery.of(sheetContext).viewInsets.bottom + 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.classicCard(_isDark),
                    border: Border(
                      top: BorderSide(color: AppColors.classicBorder(_isDark)),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: outcome.isEmpty
                          ? null
                          : () {
                              AppHaptics.tap();
                              Navigator.pop(sheetContext, true);
                            },
                      icon: const Icon(Icons.save_rounded),
                      label: const Text(
                        'حفظ الفيدباك',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.navy,
                        disabledBackgroundColor: AppColors.classicInner(
                          _isDark,
                        ),
                        disabledForegroundColor: AppColors.classicHint(_isDark),
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (save != true) return;
    setState(() => _busy = true);
    try {
      final result = await _service.logOutcome({
        'feedbackId': row['ExistingFeedbackId'],
        'kind': row['Kind'],
        'partyId': row['PartyId'],
        'clientName': row['ClientName'],
        'phone': row['Phone'],
        'opportunityId': row['OpportunityId'],
        'transactionId': row['TransactionId'],
        'complaintId': row['ComplaintId'],
        'visitInteractionId': row['VisitInteractionId'],
        'sourceDate': row['SourceDate'],
        'channel': channel,
        'outcome': outcome,
        'satisfaction': satisfaction > 0 ? satisfaction : null,
        'notes': notes.text.trim(),
        'employeeNotes': employeeNotes.text.trim(),
        'nextCallDate': outcome == 'CallbackLater'
            ? nextCallDate?.toIso8601String()
            : null,
        'markSkipped': skipped,
      });
      if (!mounted) return;
      _message('${result['message'] ?? 'تم حفظ الفيدباك'}');
      await _load();
    } catch (error) {
      if (mounted) _message(error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _sectionTitle(String text) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Text(
      text,
      style: TextStyle(
        color: AppColors.classicText(_isDark),
        fontSize: 14,
        fontWeight: FontWeight.w900,
      ),
    ),
  );

  InputDecoration _fieldDecoration(String label) => InputDecoration(
    labelText: label,
    labelStyle: TextStyle(color: AppColors.classicText2(_isDark), fontSize: 13),
    filled: true,
    fillColor: AppColors.classicInner(_isDark),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
    ),
  );

  Future<void> _call(String? phone) async {
    if (phone == null || phone.trim().isEmpty) return;
    await launchUrl(Uri.parse('tel:${phone.trim()}'));
  }

  Future<void> _whatsapp(String? phone) async {
    if (phone == null || phone.trim().isEmpty) return;
    var value = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (value.startsWith('0')) value = '2$value';
    await launchUrl(
      Uri.parse('https://wa.me/$value'),
      mode: LaunchMode.externalApplication,
    );
  }

  void _openSource(Map<String, dynamic> row) {
    final kind = '${row['Kind'] ?? ''}';
    if (kind == 'ComplaintFollowUp' && _int(row['ComplaintId']) > 0) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ComplaintDetailsScreen(
            complaintId: _int(row['ComplaintId']),
            userId: widget.userId,
            username: widget.username,
          ),
        ),
      );
      return;
    }
    if ((kind == 'Delivery' || kind == 'SalesInvoice') &&
        _int(row['TransactionId']) > 0) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => InvoiceDetailsScreen(
            transactionId: _int(row['TransactionId']),
            username: widget.username,
          ),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClientCardScreen(
          userId: widget.userId,
          username: widget.username,
          initialPartyId: _int(row['PartyId']),
        ),
      ),
    );
  }

  void _message(String text, {bool error = false}) {
    AppSnackbar.show(
      context,
      text,
      type: AppSnackbar.typeFor(error ? AppColors.error : AppColors.success),
      backgroundColor: error ? AppColors.error : AppColors.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_CustomerCare'),
        backgroundColor: AppColors.classicBg(_isDark),
        body: Stack(
          children: [
            RefreshIndicator(
              color: AppColors.gold,
              onRefresh: _load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _header()),
                  SliverToBoxAdapter(child: _indicators()),
                  if (_hasFilters) SliverToBoxAdapter(child: _activeFilters()),
                  if (_loading)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: AppLoading(
                          message: 'جاري تحميل طوابير خدمة العملاء',
                        ),
                      ),
                    )
                  else if (_error != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: AppError(message: _error!, onRetry: _load),
                      ),
                    )
                  else if (_rows.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: AppEmpty(
                          message: 'لا توجد حالات في هذا الطابور',
                          hint: _hasFilters
                              ? 'جرّب تغيير المدة أو إظهار الحالات التي تم التواصل معها\nالفلتر الحالي: ${_filterDesc()}'
                              : 'جرّب تغيير المدة أو إظهار الحالات التي تم التواصل معها',
                          icon: Icons.support_agent_rounded,
                          onRefresh: _hasFilters ? _clearFilters : _load,
                          refreshLabel: _hasFilters ? 'مسح الفلاتر' : 'تحديث',
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        18,
                        4,
                        18,
                        28,
                      ),
                      sliver: SliverList.builder(
                        itemCount: _rows.length,
                        itemBuilder: (_, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _queueCard(_rows[index]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_busy)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.28),
                  child: const Center(
                    child: CircularProgressIndicator(color: AppColors.gold),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _filterDesc() {
    final parts = <String>[];
    if (_from != null) parts.add('من ${_dateAr(_from)}');
    if (_to != null) parts.add('إلى ${_dateAr(_to)}');
    if (_includeContacted) parts.add('إظهار المتواصل معهم');
    return parts.join(' • ');
  }

  // ═══════════ الهيدر الكحلي المدمج + بلاطات الطوابير ═══════════
  Widget _header() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navyLight, AppColors.navy],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const AppDrawerMenuButton(),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'خدمة العملاء',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        height: 1.15,
                      ),
                    ),
                  ),
                  _headerCircleBtn(Icons.history_rounded, () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CustomerCareHistoryScreen(
                          userId: widget.userId,
                          username: widget.username,
                        ),
                      ),
                    );
                  }, tooltip: 'السجل والتقرير'),
                  const SizedBox(width: 8),
                  _headerCircleBtn(
                    Icons.tune_rounded,
                    _openFilters,
                    tooltip: 'الفلاتر',
                    badge: _hasFilters,
                  ),
                  const SizedBox(width: 8),
                  _headerCircleBtn(Icons.refresh_rounded, _busy ? null : _load),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: 44,
                height: 3,
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'متابعة تجربة العميل',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.goldLight,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'زيارات، فواتير، تسليمات، شكاوى، ومواعيد إعادة الاتصال',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 16),
              // بلاطات الطوابير المتساوية بعدّادات حقيقية — هي الفلتر
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _queueTile(
                    'visits',
                    'زيارات المعرض',
                    _kpis['OpenVisits'],
                    Icons.storefront_rounded,
                  ),
                  const SizedBox(width: 6),
                  _queueTile(
                    'salesInvoices',
                    'قبل التسليم',
                    _kpis['OpenSalesInvoices'],
                    Icons.receipt_long_rounded,
                  ),
                  const SizedBox(width: 6),
                  _queueTile(
                    'deliveries',
                    'بعد التسليم',
                    _kpis['OpenDeliveries'],
                    Icons.local_shipping_rounded,
                  ),
                  const SizedBox(width: 6),
                  _queueTile(
                    'complaints',
                    'متابعة الشكاوى',
                    _kpis['OpenComplaints'],
                    Icons.report_problem_rounded,
                  ),
                  const SizedBox(width: 6),
                  _queueTile(
                    'callbacks',
                    'اتصال لاحق',
                    _kpis['CallbackCount'],
                    Icons.event_repeat_rounded,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerCircleBtn(
    IconData icon,
    VoidCallback? onTap, {
    String? tooltip,
    bool badge = false,
  }) {
    final button = Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: CircleBorder(
        side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap == null
            ? null
            : () {
                AppHaptics.tap();
                onTap();
              },
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            children: [
              Center(child: Icon(icon, color: Colors.white, size: 21)),
              if (badge)
                PositionedDirectional(
                  end: 8,
                  top: 8,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: AppColors.gold,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }

  Widget _queueTile(String tab, String label, dynamic value, IconData icon) {
    final active = _tab == tab;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          AppHaptics.selection();
          setState(() => _tab = tab);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: const BoxConstraints(minHeight: 92),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          decoration: BoxDecoration(
            color: active
                ? AppColors.gold.withValues(alpha: 0.20)
                : Colors.white.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: active
                  ? AppColors.gold
                  : Colors.white.withValues(alpha: 0.14),
              width: active ? 1.4 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: active
                    ? AppColors.goldLight
                    : Colors.white.withValues(alpha: 0.75),
                size: 21,
              ),
              const SizedBox(height: 5),
              Text(
                '${_int(value)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? AppColors.goldLight : Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active
                      ? AppColors.goldLight
                      : Colors.white.withValues(alpha: 0.7),
                  fontSize: 11,
                  fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // مؤشرات كحلي/ذهبي: تم اليوم / إجمالي مكتمل / رضا متوسط / إيجابي
  // (زيارات مفتوحة وشكاوى واتصال لاحق عدّاداتها على بلاطات الطوابير)
  Widget _indicators() {
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 6),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.classicCard(_isDark),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: _isDark ? 0.35 : 0.10),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          _indicator(
            'تم اليوم',
            '${_int(_kpis['DoneToday'])}',
            Icons.check_circle_rounded,
          ),
          _indicatorDivider(),
          _indicator(
            'إجمالي مكتمل',
            '${_int(_kpis['DoneTotal'])}',
            Icons.done_all_rounded,
          ),
          _indicatorDivider(),
          _indicator(
            'رضا متوسط',
            _kpis['AvgSatisfaction'] == null
                ? '—'
                : _num(_kpis['AvgSatisfaction']).toStringAsFixed(1),
            Icons.star_rounded,
          ),
          _indicatorDivider(),
          _indicator(
            'إيجابي',
            '${_int(_kpis['PositiveCount'])}',
            Icons.sentiment_very_satisfied_rounded,
          ),
        ],
      ),
    );
  }

  Widget _indicatorDivider() =>
      Container(width: 1, height: 44, color: AppColors.classicBorder(_isDark));

  Widget _indicator(String label, String value, IconData icon) => Expanded(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: AppColors.classicGold(_isDark), size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _isDark ? Colors.white : AppColors.navy,
            fontSize: 19,
            fontWeight: FontWeight.w900,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.classicText2(_isDark),
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  Widget _activeFilters() {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 18, 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: _openFilters,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 6, 8),
          decoration: BoxDecoration(
            color: AppColors.classicCard(_isDark),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.gold),
          ),
          child: Row(
            children: [
              Icon(
                Icons.tune_rounded,
                size: 17,
                color: AppColors.classicGold(_isDark),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _filterDesc(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.classicText(_isDark),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                onPressed: _clearFilters,
                icon: Icon(
                  Icons.close_rounded,
                  size: 19,
                  color: AppColors.classicError(_isDark),
                ),
                tooltip: 'مسح الفلاتر',
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════ كارت الطابور: كل البيانات منظمة ═══════════
  Widget _queueCard(Map<String, dynamic> row) {
    final kind = '${row['Kind'] ?? ''}';
    final status = '${row['FeedbackStatus'] ?? ''}';
    final callback = row['NextCallDate'] != null;
    final color = _kindColor(kind);
    final phone = _field(row['Phone']);
    final title = _field(row['Title']);
    final channel = _field(row['Channel']);
    final satisfaction = _int(row['Satisfaction']);
    final sourceDate = _dateAr(row['SourceDate']);
    final nextDate = callback ? _dateAr(row['NextCallDate']) : '';

    final meta = <_Meta>[
      _Meta(
        'العنوان',
        title.isEmpty ? _kindName(kind) : title,
        Icons.description_outlined,
      ),
      _Meta('النوع', _kindName(kind), Icons.category_outlined),
      if (sourceDate != '—')
        _Meta('تاريخ المصدر', sourceDate, Icons.event_rounded, oneLine: true),
      if (callback && nextDate != '—')
        _Meta(
          'موعد المتابعة',
          nextDate,
          Icons.event_repeat_rounded,
          oneLine: true,
          valueColor: _callbackColor(row['NextCallDate']),
        ),
      if (channel.isNotEmpty) _Meta('القناة', channel, Icons.forum_outlined),
      if (satisfaction > 0)
        _Meta(
          'الرضا',
          '$satisfaction/5',
          Icons.star_rounded,
          stars: satisfaction,
        ),
      if (phone.isNotEmpty)
        _Meta('الهاتف', phone, Icons.smartphone_rounded, ltr: true),
    ];

    final (badgeText, badgeColor) = switch ((status, callback)) {
      ('Done', _) => ('تم التواصل', AppColors.classicSuccess(_isDark)),
      ('Open', true) => ('متابعة مجدولة', AppColors.classicGold(_isDark)),
      ('Skipped', _) => ('مُسقطة', AppColors.classicError(_isDark)),
      _ => ('جديدة', color),
    };

    return Container(
      decoration: BoxDecoration(
        color: AppColors.classicCard(_isDark),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: _isDark ? 0.35 : 0.07),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        // بلا IntrinsicHeight: شبكة البيانات LayoutBuilder، والشريط
        // PositionedDirectional بارتفاع الكارت نفسه.
        child: Stack(
          children: [
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: 5,
              child: Container(color: color),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 5),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: color.withValues(
                              alpha: _isDark ? 0.22 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(_kindIcon(kind), color: color, size: 24),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Text(
                            '${row['ClientName'] ?? 'عميل'}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.classicText(_isDark),
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _badge(badgeText, badgeColor),
                      ],
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.classicBorder(_isDark),
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) => _metaGrid(
                          meta,
                          single:
                              constraints.maxWidth < 260 ||
                              MediaQuery.textScalerOf(context).scale(1) > 1.3,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.classicBorder(_isDark),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _actionBtn(
                            label: 'اتصال',
                            icon: Icons.call_rounded,
                            bg: AppColors.navy,
                            fg: Colors.white,
                            border: _isDark
                                ? AppColors.gold.withValues(alpha: 0.45)
                                : null,
                            onTap: phone.isEmpty
                                ? null
                                : () => _call('${row['Phone']}'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _actionBtn(
                            label: 'واتساب',
                            whatsapp: true,
                            bg: AppColors.whatsapp,
                            fg: AppColors.navyDark,
                            onTap: phone.isEmpty
                                ? null
                                : () => _whatsapp('${row['Phone']}'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _actionBtn(
                            label: 'فتح المصدر',
                            icon: Icons.open_in_new_rounded,
                            bg: _isDark ? AppColors.darkCard : Colors.white,
                            fg: AppColors.classicGold(_isDark),
                            border: AppColors.gold,
                            onTap: () => _openSource(row),
                          ),
                        ),
                        if (_can('canLog')) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: _actionBtn(
                              label: row['ExistingFeedbackId'] == null
                                  ? 'تسجيل نتيجة'
                                  : 'تحديث النتيجة',
                              icon: Icons.rate_review_rounded,
                              bg: AppColors.gold,
                              fg: AppColors.navy,
                              onTap: _busy ? null : () => _log(row),
                            ),
                          ),
                        ],
                      ],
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

  Widget _badge(String text, Color color) => Container(
    constraints: const BoxConstraints(maxWidth: 130),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: _isDark ? 0.22 : 0.12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      maxLines: 2,
      textAlign: TextAlign.center,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: color,
        fontSize: 11.5,
        fontWeight: FontWeight.w900,
      ),
    ),
  );

  Widget _metaGrid(List<_Meta> meta, {bool single = false}) {
    final rows = <Widget>[];
    final step = single ? 1 : 2;
    for (var i = 0; i < meta.length; i += step) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _metaCell(meta[i])),
            if (!single) ...[
              const SizedBox(width: 8),
              Expanded(
                child: i + 1 < meta.length
                    ? _metaCell(meta[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _metaCell(_Meta m) {
    final valueStyle = TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w800,
      height: 1.3,
      color: m.valueColor ?? (_isDark ? Colors.white : AppColors.navy),
    );
    Widget value = Text(
      m.value,
      maxLines: m.oneLine ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: valueStyle,
    );
    if (m.oneLine) {
      value = FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(m.value, maxLines: 1, softWrap: false, style: valueStyle),
      );
    }
    if (m.ltr) {
      value = Align(
        alignment: AlignmentDirectional.centerStart,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            m.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: valueStyle,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_isDark),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(m.icon, size: 16, color: AppColors.classicText2(_isDark)),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: AppColors.classicText2(_isDark),
                  ),
                ),
                const SizedBox(height: 2),
                value,
                if (m.stars != null) ...[
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(
                      5,
                      (index) => Icon(
                        index < m.stars!
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        size: 15,
                        color: AppColors.classicWarning(_isDark),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBtn({
    required String label,
    IconData? icon,
    bool whatsapp = false,
    required Color bg,
    required Color fg,
    Color? border,
    VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    final effBg = enabled ? bg : bg.withValues(alpha: 0.35);
    final effFg = enabled ? fg : fg.withValues(alpha: 0.6);
    return Material(
      color: effBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap == null
            ? null
            : () {
                AppHaptics.tap();
                onTap();
              },
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: border == null
                ? null
                : Border.all(
                    color: enabled ? border : border.withValues(alpha: 0.4),
                    width: 1.4,
                  ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (whatsapp)
                  FaIcon(FontAwesomeIcons.whatsapp, size: 17, color: effFg)
                else
                  Icon(icon, size: 17, color: effFg),
                const SizedBox(width: 5),
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: effFg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _kindName(String kind) => _kindNames[kind] ?? kind;

  IconData _kindIcon(String kind) => switch (kind) {
    'Visit' => Icons.storefront_rounded,
    'Delivery' => Icons.local_shipping_rounded,
    'SalesInvoice' => Icons.receipt_long_rounded,
    'ComplaintFollowUp' => Icons.report_problem_rounded,
    _ => Icons.support_agent_rounded,
  };

  Color _kindColor(String kind) => switch (kind) {
    'Visit' => AppColors.classicInfo(_isDark),
    'Delivery' => AppColors.classicSuccess(_isDark),
    'SalesInvoice' => AppColors.classicWarning(_isDark),
    'ComplaintFollowUp' => AppColors.classicError(_isDark),
    _ => AppColors.classicGold(_isDark),
  };

  IconData _outcomeIcon(String outcome) => switch (outcome) {
    'Positive' => Icons.sentiment_very_satisfied_rounded,
    'Neutral' => Icons.sentiment_neutral_rounded,
    'Negative' => Icons.sentiment_dissatisfied_rounded,
    'NoAnswer' => Icons.phone_missed_rounded,
    'NotInterested' => Icons.block_rounded,
    'CallbackLater' => Icons.event_repeat_rounded,
    _ => Icons.help_outline_rounded,
  };

  Color _outcomeColor(String outcome) => switch (outcome) {
    'Positive' => AppColors.classicSuccess(_isDark),
    'Neutral' => AppColors.classicInfo(_isDark),
    'Negative' => AppColors.classicError(_isDark),
    'NoAnswer' => AppColors.classicWarning(_isDark),
    'NotInterested' => AppColors.classicText2(_isDark),
    'CallbackLater' => AppColors.classicGold(_isDark),
    _ => _isDark ? Colors.white : AppColors.navy,
  };

  Color _callbackColor(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    if (date == null) return AppColors.classicGold(_isDark);
    return date.isBefore(DateTime.now())
        ? AppColors.classicError(_isDark)
        : AppColors.classicGold(_isDark);
  }

  /// تاريخ عربي في سطر واحد: 17 ديسمبر 2025
  String _dateAr(dynamic value) {
    final date = value is DateTime
        ? value
        : DateTime.tryParse('${value ?? ''}');
    return date == null ? '—' : DateFormat('d MMM yyyy', 'ar').format(date);
  }
}

/// خلية شبكة موسومة في كارت الطابور.
class _Meta {
  final String label;
  final String value;
  final IconData icon;
  final bool ltr;
  final bool oneLine;
  final int? stars;
  final Color? valueColor;

  const _Meta(
    this.label,
    this.value,
    this.icon, {
    this.ltr = false,
    this.oneLine = false,
    this.stars,
    this.valueColor,
  });
}
