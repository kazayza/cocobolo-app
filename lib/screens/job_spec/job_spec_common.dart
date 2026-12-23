import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_spec_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';

/// مكوّنات الجوب أوردر المشتركة — بلغة فرع design/tokens نفسها
/// (كحلي #102139 وذهبي #C8A95E وبطاقات منظمة على كريمي وبلاطات
/// حالة وشارات) عبر مكوّنات التصنيع المشتركة، وخط الإعدادات من
/// الثيم. بطاقات المنتجات بلا أسعار إطلاقًا.

const List<String> jsTiers = ['CClass', 'Premium', 'Elite'];
const Map<String, String> jsTierLabels = {
  'CClass': 'ستاندرد',
  'Premium': 'بريميوم',
  'Elite': 'إيليت',
};

String jsMoney(dynamic v) {
  final n = mNum(v);
  return '${NumberFormat('#,##0.00').format(n)} جـ';
}

/// شارة حالة تسعير: اللون والأيقونة من الحالة نفسها.
Widget jsStatusBadge(bool isDark, Map<String, dynamic> card) {
  final label = mStr(card['statusName'], 'غير محدد');
  final (Color color, IconData icon) = mBool(card['cannotPrice'])
      ? (AppColors.classicError(isDark), Icons.block_rounded)
      : mBool(card['isPriced'])
          ? (AppColors.classicSuccess(isDark), Icons.verified_rounded)
          : mBool(card['needsReply'])
              ? (AppColors.classicWarning(isDark), Icons.hourglass_top_rounded)
              : (
                  isDark ? AppColors.neutralLight : AppColors.neutral,
                  Icons.edit_note_rounded
                );
  return StatusBadge(label: label, color: color, icon: icon, small: true);
}

/// صورة منتج/قطعة/بديل بإطار ذهبي شعري، وبدون صورة مكان هادئ.
Widget jsImage(bool isDark, dynamic url, {double size = 72}) {
  final full = JobSpecService.imageUrl(url);
  return ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.md),
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        border: Border.all(color: AppColors.classicBorder(isDark)),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: full.isEmpty
          ? Icon(
              Icons.image_not_supported_rounded,
              color: AppColors.classicText2(isDark),
              size: 24,
            )
          : Image.network(
              full,
              headers: JobSpecService.imageHeaders,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Icon(
                Icons.broken_image_rounded,
                color: AppColors.classicText2(isDark),
                size: 24,
              ),
            ),
    ),
  );
}

/// سطور المواصفات الثلاثة كما في بلازور: الحقيقية، و«بدون»، والمقاس.
Widget jsSpecText(BuildContext context, bool isDark, dynamic specText) {
  final map = mMap(specText);
  final real = mStr(map['real']);
  final none = mStr(map['none']);
  final size = mStr(map['size']);
  if (real.isEmpty && none.isEmpty && size.isEmpty) {
    return const SizedBox.shrink();
  }
  final textTheme = Theme.of(context).textTheme;
  Widget line(String text, Color color, FontWeight weight) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          text,
          style: textTheme.bodyMedium?.copyWith(
            color: color,
            fontSize: 12.5,
            fontWeight: weight,
            height: 1.5,
          ),
        ),
      );
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (real.isNotEmpty)
        line(real, AppColors.classicText(isDark), FontWeight.w600),
      if (none.isNotEmpty)
        line(none, AppColors.classicText2(isDark), FontWeight.w500),
      if (size.isNotEmpty)
        line(size, AppColors.classicGold(isDark), FontWeight.w800),
    ],
  );
}

/// رسالة نجاح/خطأ موحدة.
void jsSnack(BuildContext context, String message, {bool error = false}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor:
          error ? AppColors.classicError(isDark) : AppColors.navy,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

// ═══ شيت تكلفة المصنع ثلاثي الباقات ═══

/// بند شيت واحد: الاسم والبيان والملاحظات والكمية مشتركة،
/// والمبلغ لكل باقة — كما في FactoryCostGrid في بلازور.
class JsCostLine {
  String name;
  String statement;
  String notes;
  double quantity;
  final Map<String, double> amounts;

  JsCostLine({
    this.name = '',
    this.statement = '',
    this.notes = '',
    this.quantity = 0,
    Map<String, double>? amounts,
  }) : amounts = amounts ?? {for (final t in jsTiers) t: 0};

  bool get isBlank =>
      name.trim().isEmpty &&
      statement.trim().isEmpty &&
      notes.trim().isEmpty &&
      quantity == 0 &&
      amounts.values.every((a) => a == 0);
}

/// شيت الثلاث باقات القابل للتحرير في مكانه.
class JsCostSheet {
  final List<JsCostLine> lines;
  final Map<String, double> packaging;
  final Map<String, double> internalTransport;
  final Map<String, double> delivery;
  final Map<String, bool> loadedWithData;
  bool touched;

  JsCostSheet({
    List<JsCostLine>? lines,
    Map<String, double>? packaging,
    Map<String, double>? internalTransport,
    Map<String, double>? delivery,
    Map<String, bool>? loadedWithData,
    this.touched = false,
  })  : lines = lines ?? [],
        packaging = packaging ?? {for (final t in jsTiers) t: 0},
        internalTransport =
            internalTransport ?? {for (final t in jsTiers) t: 0},
        delivery = delivery ?? {for (final t in jsTiers) t: 0},
        loadedWithData =
            loadedWithData ?? {for (final t in jsTiers) t: false};

  /// من استجابة الخادم: باقة لكل مفتاح، والبنود تُحاذى بالترتيب.
  factory JsCostSheet.fromApi(dynamic raw) {
    final map = mMap(raw);
    final perTier = {for (final t in jsTiers) t: mMap(map[t])};
    var count = 0;
    for (final t in jsTiers) {
      final lines = mList(perTier[t]!['lines']);
      if (lines.length > count) count = lines.length;
    }
    final lines = <JsCostLine>[];
    for (var i = 0; i < count; i++) {
      Map<String, dynamic> at(String tier) {
        final list = mList(perTier[tier]!['lines']);
        return i < list.length ? list[i] : const {};
      }

      final first = at('CClass').isNotEmpty
          ? at('CClass')
          : (at('Premium').isNotEmpty ? at('Premium') : at('Elite'));
      lines.add(JsCostLine(
        name: mStr(first['name']),
        statement: mStr(first['statement']),
        notes: mStr(first['notes']),
        quantity: mNum(first['quantity']),
        amounts: {for (final t in jsTiers) t: mNum(at(t)['amount'])},
      ));
    }
    return JsCostSheet(
      lines: lines,
      packaging: {for (final t in jsTiers) t: mNum(perTier[t]!['packaging'])},
      internalTransport: {
        for (final t in jsTiers) t: mNum(perTier[t]!['internalTransport'])
      },
      delivery: {for (final t in jsTiers) t: mNum(perTier[t]!['delivery'])},
      loadedWithData: {
        for (final t in jsTiers) t: mBool(perTier[t]!['loadedWithData'])
      },
    );
  }

  double direct(String tier) =>
      lines.fold(0.0, (sum, l) => sum + (l.amounts[tier] ?? 0));

  double base(String tier) =>
      direct(tier) + (packaging[tier] ?? 0) + (internalTransport[tier] ?? 0);

  double indirect(String tier) => base(tier) * 0.15;
  double profit(String tier) => (base(tier) + indirect(tier)) * 0.05;
  double deviation(String tier) => base(tier) * 0.02;
  double total(String tier) =>
      base(tier) +
      indirect(tier) +
      profit(tier) +
      deviation(tier) +
      (delivery[tier] ?? 0);

  bool hasAmounts(String tier) =>
      (packaging[tier] ?? 0) != 0 ||
      (internalTransport[tier] ?? 0) != 0 ||
      (delivery[tier] ?? 0) != 0 ||
      lines.any((l) => (l.amounts[tier] ?? 0) != 0);

  /// بيان إجباري لأي بند مملوء — رسالة بلازور نفسها.
  String? statementError() {
    for (final line in lines) {
      final filled = line.quantity != 0 ||
          line.notes.trim().isNotEmpty ||
          line.amounts.values.any((a) => a != 0);
      if (filled && line.statement.trim().isEmpty) {
        final label = line.name.trim().isEmpty
            ? 'بند بلا اسم'
            : 'البند «${line.name.trim()}»';
        return 'البيان إجباري: $label له مبلغ أو كمية أو ملحوظة وبيان فارغ.';
      }
    }
    return null;
  }

  Map<String, dynamic> toApi() {
    return {
      for (final tier in jsTiers)
        tier: {
          'packaging': packaging[tier] ?? 0,
          'internalTransport': internalTransport[tier] ?? 0,
          'delivery': delivery[tier] ?? 0,
          'touched': touched,
          'loadedWithData': loadedWithData[tier] ?? false,
          'lines': [
            for (final line in lines)
              if (!line.isBlank)
                {
                  'name': line.name.trim(),
                  'statement': line.statement.trim(),
                  'notes': line.notes.trim(),
                  'quantity': line.quantity,
                  'amount': line.amounts[tier] ?? 0,
                },
          ],
        },
    };
  }
}

/// محرر شيت التكلفة: بنود بأسماء الكتالوج أو بند جديد، وصفوف
/// الحساب السبعة كما في بلازور (مباشرة، تغليف، نقل داخلي، غير
/// مباشرة 15%، أرباح المصنع 5%، انحراف 2%، نقل وتسليم، الإجمالي).
class JsCostSheetEditor extends StatefulWidget {
  final JsCostSheet sheet;
  final List<String> itemNames;
  final bool readOnly;
  final VoidCallback? onChanged;

  const JsCostSheetEditor({
    super.key,
    required this.sheet,
    this.itemNames = const [],
    this.readOnly = false,
    this.onChanged,
  });

  @override
  State<JsCostSheetEditor> createState() => _JsCostSheetEditorState();
}

class _JsCostSheetEditorState extends State<JsCostSheetEditor> {
  final Map<String, TextEditingController> _controllers = {};

  TextEditingController _ctrl(String key, String initial) {
    return _controllers.putIfAbsent(
      key,
      () => TextEditingController(text: initial),
    );
  }

  String _numText(double v) {
    if (v == 0) return '';
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  }

  void _touch() {
    widget.sheet.touched = true;
    widget.onChanged?.call();
    setState(() {});
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field({
    required String key,
    required String initial,
    required String hint,
    required ValueChanged<String> onChanged,
    bool number = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextField(
      controller: _ctrl(key, initial),
      enabled: !widget.readOnly,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      onChanged: (v) {
        onChanged(v);
        _touch();
      },
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.classicText(isDark),
            fontSize: 13,
          ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          color: AppColors.classicHint(isDark),
          fontSize: 12,
        ),
        isDense: true,
        filled: true,
        fillColor: AppColors.classicInner(isDark),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(
            color: AppColors.classicGold(isDark).withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }

  Widget _tierAmounts({
    required String keyPrefix,
    required Map<String, double> values,
  }) {
    return Row(
      children: [
        for (final tier in jsTiers) ...[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  jsTierLabels[tier]!,
                  style: TextStyle(
                    color: AppColors.classicGold(
                        Theme.of(context).brightness == Brightness.dark),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                _field(
                  key: '$keyPrefix-$tier',
                  initial: _numText(values[tier] ?? 0),
                  hint: '0',
                  number: true,
                  onChanged: (v) =>
                      values[tier] = double.tryParse(v.trim()) ?? 0,
                ),
              ],
            ),
          ),
          if (tier != jsTiers.last) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _calcRow(String label, double Function(String tier) value,
      {bool total = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: total ? AppColors.navy : AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: total
              ? AppColors.gold.withValues(alpha: 0.55)
              : AppColors.classicBorder(isDark),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: textTheme.bodyMedium?.copyWith(
                color: total
                    ? AppColors.goldLight
                    : AppColors.classicText2(isDark),
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          for (final tier in jsTiers)
            Expanded(
              child: Text(
                jsMoney(value(tier)),
                textAlign: TextAlign.end,
                style: textTheme.bodyMedium?.copyWith(
                  color: total
                      ? AppColors.classicText(true)
                      : AppColors.classicText(isDark),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheet = widget.sheet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.readOnly) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in widget.itemNames)
                MChip(
                  label: name,
                  active: false,
                  icon: Icons.add_rounded,
                  onTap: () {
                    sheet.lines.add(JsCostLine(name: name));
                    _touch();
                  },
                ),
              MChip(
                label: 'بند جديد',
                active: true,
                icon: Icons.add_circle_rounded,
                onTap: () {
                  sheet.lines.add(JsCostLine());
                  _touch();
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (sheet.lines.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              widget.readOnly
                  ? 'لا توجد بنود تكلفة محفوظة.'
                  : 'أضف بندًا من الأسماء أو «بند جديد».',
              style: TextStyle(
                color: AppColors.classicText2(isDark),
                fontSize: 12.5,
              ),
            ),
          ),
        for (var i = 0; i < sheet.lines.length; i++) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        key: 'line-$i-name',
                        initial: sheet.lines[i].name,
                        hint: 'البند',
                        onChanged: (v) => sheet.lines[i].name = v,
                      ),
                    ),
                    if (!widget.readOnly)
                      IconButton(
                        tooltip: 'حذف البند',
                        constraints:
                            const BoxConstraints(minWidth: 44, minHeight: 44),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.classicError(isDark),
                        ),
                        onPressed: () {
                          sheet.lines.removeAt(i);
                          _controllers.removeWhere(
                              (key, _) => key.startsWith('line-'));
                          _touch();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: _field(
                        key: 'line-$i-statement',
                        initial: sheet.lines[i].statement,
                        hint: 'البيان *',
                        onChanged: (v) => sheet.lines[i].statement = v,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: _field(
                        key: 'line-$i-notes',
                        initial: sheet.lines[i].notes,
                        hint: 'ملاحظة',
                        onChanged: (v) => sheet.lines[i].notes = v,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _field(
                        key: 'line-$i-qty',
                        initial: _numText(sheet.lines[i].quantity),
                        hint: 'الكمية',
                        number: true,
                        onChanged: (v) => sheet.lines[i].quantity =
                            double.tryParse(v.trim()) ?? 0,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _tierAmounts(
                  keyPrefix: 'line-$i-amount',
                  values: sheet.lines[i].amounts,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        _calcRow('1. تكاليف مباشرة', sheet.direct),
        const SizedBox(height: 6),
        Text(
          '2. تغليف',
          style: TextStyle(
            color: AppColors.classicText2(isDark),
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        _tierAmounts(keyPrefix: 'pack', values: sheet.packaging),
        const SizedBox(height: 10),
        Text(
          '3. نقل داخلي',
          style: TextStyle(
            color: AppColors.classicText2(isDark),
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        _tierAmounts(keyPrefix: 'internal', values: sheet.internalTransport),
        _calcRow('4. غير مباشرة 15%', sheet.indirect),
        _calcRow('5. أرباح المصنع 5%', sheet.profit),
        _calcRow('6. انحراف 2%', sheet.deviation),
        const SizedBox(height: 10),
        Text(
          '7. نقل وتسليم',
          style: TextStyle(
            color: AppColors.classicText2(isDark),
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        _tierAmounts(keyPrefix: 'delivery', values: sheet.delivery),
        _calcRow('الإجمالي', sheet.total, total: true),
      ],
    );
  }
}
