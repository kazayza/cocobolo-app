import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/hr_parity_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../add_exemption_screen.dart';
import 'exemption_status.dart';
import 'hr_common.dart';

/// «إعفاءاتي» — طلبات الموظف المرتبط بالحساب بعدّادات حالتها،
/// بمرآة صفحة الويب، وإنشاء طلب جديد بالنموذج القائم نفسه.
class MyExemptionsScreen extends StatefulWidget {
  final int userId;
  final String username;
  final Map<String, dynamic>? previewData;

  const MyExemptionsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.previewData,
  });

  @override
  State<MyExemptionsScreen> createState() => _MyExemptionsScreenState();
}

class _MyExemptionsScreenState extends State<MyExemptionsScreen> {
  final HrParityService _service = HrParityService();
  String? _status;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  bool get _isDark => hrIsDark();

  @override
  void initState() {
    super.initState();
    if (widget.previewData != null) {
      _data = widget.previewData;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getMyExemptions(status: _status);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _add() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddExemptionScreen(username: widget.username),
      ),
    );
    if (result == true && mounted) await _load();
  }

  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse(hrStr(value));
    if (date == null) return hrStr(value, '—');
    return DateFormat('EEEE yyyy/MM/dd', 'ar').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final data = _data ?? const <String, dynamic>{};
    final employee = data['employee'] is Map
        ? Map<String, dynamic>.from(data['employee'] as Map)
        : <String, dynamic>{};
    final counts = data['counts'] is Map
        ? Map<String, dynamic>.from(data['counts'] as Map)
        : <String, dynamic>{};
    final rows = hrRows(data['rows']);
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.myExemptions),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: hrAppBar(
        context,
        title: 'طلباتي',
        route: FormNames.myExemptions,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const AppLoading()
          : _error != null
              ? AppError(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.lg,
                      AppSpacing.page,
                      AppSpacing.xxl,
                    ),
                    children: [
                      hrAnchor(
                        isDark,
                        title: hrStr(employee['FullName'], 'طلباتي'),
                        subtitle: 'إذن • مأمورية • مهمة رسمية • انصراف مبكر',
                        icon: Icons.event_available_rounded,
                        action: hrPrimaryButton(
                          isDark,
                          label: 'طلب جديد',
                          icon: Icons.add_rounded,
                          onPressed: _add,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        childAspectRatio: 2.35,
                        mainAxisSpacing: AppSpacing.sm,
                        crossAxisSpacing: AppSpacing.sm,
                        children: [
                          hrStatTile(isDark,
                              label: 'كل الطلبات',
                              value: '${hrInt(counts['total'])}',
                              icon: Icons.list_alt_rounded),
                          hrStatTile(isDark,
                              label: 'قيد الاعتماد',
                              value: '${hrInt(counts['pending'])}',
                              icon: Icons.hourglass_top_rounded,
                              color: AppColors.classicWarning(isDark)),
                          hrStatTile(isDark,
                              label: 'معتمدة',
                              value: '${hrInt(counts['approved'])}',
                              icon: Icons.check_circle_rounded,
                              color: AppColors.classicSuccess(isDark)),
                          hrStatTile(isDark,
                              label: 'مرفوضة',
                              value: '${hrInt(counts['rejected'])}',
                              icon: Icons.cancel_rounded,
                              color: AppColors.classicError(isDark)),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _statusChips(isDark),
                      const SizedBox(height: AppSpacing.lg),
                      if (rows.isEmpty)
                        const AppEmpty(
                          icon: Icons.event_available_outlined,
                          message: 'لا توجد طلبات مطابقة',
                          hint: 'أنشئ طلبًا جديدًا عند الحاجة',
                        )
                      else
                        for (var i = 0; i < rows.length; i++) ...[
                          if (i > 0) const SizedBox(height: AppSpacing.sm),
                          _rowCard(isDark, rows[i]),
                        ],
                    ],
                  ),
                ),
    );
  }

  Widget _statusChips(bool isDark) {
    const options = <(String?, String)>[
      (null, 'الكل'),
      ('Pending', 'قيد الاعتماد'),
      ('Approved', 'معتمدة'),
      ('Rejected', 'مرفوضة'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final option in options)
            Padding(
              padding:
                  const EdgeInsetsDirectional.only(end: AppSpacing.sm),
              child: ChoiceChip(
                label: Text(
                  option.$2,
                  style: hrText(
                    isDark,
                    size: AppType.caption,
                    weight: FontWeight.w700,
                    color:
                        _status == option.$1 ? AppColors.navy : null,
                  ),
                ),
                selected: _status == option.$1,
                onSelected: (_) {
                  setState(() => _status = option.$1);
                  _load();
                },
                selectedColor: AppColors.classicGoldChampagne,
                backgroundColor: AppColors.classicInner(isDark),
                side: BorderSide(color: AppColors.classicBorder(isDark)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rowCard(bool isDark, Map<String, dynamic> row) {
    final reason = hrStr(row['ReasonCode'], 'طلب');
    final isFullDay = row['IsFullDay'] != false && row['IsFullDay'] != 0;
    final isDeducted = row['IsDeducted'] != false && row['IsDeducted'] != 0;
    return hrCard(
      isDark,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                exemptionReasonIcon(reason),
                size: 20,
                color: exemptionReasonColor(reason, isDark),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  reason,
                  style: hrText(isDark, weight: FontWeight.w800),
                ),
              ),
              hrStatusBadge(isDark, hrStr(row['Status'], 'Pending')),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              Text(_dateLabel(row['ExemptionDate']),
                  style: hrCaption(isDark)),
              Text(
                isFullDay
                    ? 'يوم كامل'
                    : 'جزئي • ${hrMoney(row['Hours'])} ساعة',
                style: hrCaption(isDark),
              ),
              Text(
                isDeducted ? 'يُخصم من الراتب' : 'لا يُخصم من الراتب',
                style: hrCaption(
                  isDark,
                  color: isDeducted
                      ? AppColors.classicError(isDark)
                      : AppColors.classicSuccess(isDark),
                ),
              ),
            ],
          ),
          if (hrStr(row['Description']).isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(hrStr(row['Description']), style: hrText(isDark)),
          ],
          if (hrStr(row['Notes']).isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(hrStr(row['Notes']), style: hrCaption(isDark)),
          ],
          if (hrStr(row['EmployeeName']).isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text('الموظف: ${hrStr(row['EmployeeName'])}',
                style: hrCaption(isDark)),
          ],
          if (hrStr(row['CreatedBy']).isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text('المنشئ: ${hrStr(row['CreatedBy'])}',
                style: hrCaption(isDark)),
          ],
          if (hrStr(row['ApprovedBy']).isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'المعتمد / الرافض: ${hrStr(row['ApprovedBy'])}',
              style: hrCaption(isDark),
            ),
          ],
        ],
      ),
    );
  }
}
