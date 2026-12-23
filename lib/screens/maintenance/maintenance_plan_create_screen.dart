import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/maintenance_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'maintenance_common.dart';
import 'maintenance_plan_screen.dart';

/// إنشاء خطة مراحل الصيانة: اختيار المراحل اللازمة فقط من
/// العشر الثابتة، ولكل مرحلة مختارة مسؤول ومسؤول جودة مختلف
/// عنه ومواعيد اختيارية معًا، وبداية كل مرحلة بعد نهاية
/// سابقتها المختارة. لا عرض سعر شرطًا لدخول المراحل. يعيد
/// رقم الخطة المنشأة (أو الموجودة أصلًا) لمن فتحه.
class MaintenancePlanCreateScreen extends StatefulWidget {
  final int maintenanceId;
  final int userId;
  final String username;
  final String? clientName;

  const MaintenancePlanCreateScreen({
    super.key,
    required this.maintenanceId,
    required this.userId,
    required this.username,
    this.clientName,
  });

  @override
  State<MaintenancePlanCreateScreen> createState() =>
      _MaintenancePlanCreateScreenState();
}

class _StageChoice {
  final String stageName;
  final int sortOrder;
  bool selected = false;
  int? workerUserId;
  int? qualityUserId;
  DateTime? plannedStart;
  DateTime? plannedEnd;

  _StageChoice(this.stageName, this.sortOrder);
}

class _MaintenancePlanCreateScreenState
    extends State<MaintenancePlanCreateScreen> {
  final MaintenanceService _service = MaintenanceService();

  List<_StageChoice> _choices = [];
  List<(int, String)> _staff = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.planOptions();
      if (!mounted) return;
      final selections = mList(data['selections']);
      final choices = <_StageChoice>[];
      if (selections.isNotEmpty) {
        for (final selection in selections) {
          final choice = _StageChoice(
            mStr(selection['stageName']),
            mInt(selection['sortOrder']),
          )
            ..workerUserId = mInt(selection['workerUserId']) > 0
                ? mInt(selection['workerUserId'])
                : null
            ..qualityUserId = mInt(selection['qualityUserId']) > 0
                ? mInt(selection['qualityUserId'])
                : null;
          choices.add(choice);
        }
        choices.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      } else {
        for (var i = 0; i < maintFixedStages.length; i++) {
          choices.add(_StageChoice(maintFixedStages[i], i + 1));
        }
      }
      setState(() {
        _choices = choices;
        _staff = [
          for (final person in mList(data['staff']))
            (
              mInt(person['userId']),
              [
                mStr(person['fullName'], 'موظف'),
                if (mStr(person['department']).isNotEmpty)
                  mStr(person['department']),
              ].join(' — '),
            ),
        ];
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

  String? _validate() {
    final chosen = _choices.where((c) => c.selected).toList();
    if (chosen.isEmpty) {
      return 'اختر مرحلة واحدة على الأقل من المراحل العشر';
    }
    for (final choice in chosen) {
      if (choice.workerUserId == null) {
        return 'مرحلة «${choice.stageName}»: حدّد مسؤول المرحلة';
      }
      if (choice.qualityUserId == null) {
        return 'مرحلة «${choice.stageName}»: حدّد مسؤول الجودة';
      }
      if (choice.workerUserId == choice.qualityUserId) {
        return 'مرحلة «${choice.stageName}»: مسؤول الجودة لا يكون مسؤول المرحلة نفسه';
      }
      if ((choice.plannedStart == null) != (choice.plannedEnd == null)) {
        return 'مرحلة «${choice.stageName}»: حدّد تاريخي البدء والانتهاء معًا';
      }
      if (choice.plannedStart != null &&
          choice.plannedEnd!.isBefore(choice.plannedStart!)) {
        return 'مرحلة «${choice.stageName}»: تاريخ الانتهاء قبل تاريخ البدء';
      }
    }
    for (var i = 1; i < chosen.length; i++) {
      final previous = chosen[i - 1];
      final current = chosen[i];
      if (current.plannedStart != null &&
          previous.plannedEnd != null &&
          !current.plannedStart!.isAfter(previous.plannedEnd!)) {
        return 'مرحلة «${current.stageName}» تبدأ قبل انتهاء «${previous.stageName}» — الترتيب ملزم';
      }
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _service.createPlan(
        widget.maintenanceId,
        selections: [
          for (final choice in _choices.where((c) => c.selected))
            {
              'stageName': choice.stageName,
              'selected': true,
              'workerUserId': choice.workerUserId,
              'qualityUserId': choice.qualityUserId,
              if (choice.plannedStart != null)
                'plannedStart': mApiDate(choice.plannedStart!),
              if (choice.plannedEnd != null)
                'plannedEnd': mApiDate(choice.plannedEnd!),
            },
        ],
      );
      if (!mounted) return;
      mSnack(context, mStr(data['message'], 'أُنشئت خطة مراحل الصيانة'));
      final planId = mInt(data['planId']);
      if (planId > 0) {
        await Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => MaintenancePlanScreen(
              planId: planId,
              userId: widget.userId,
              username: widget.username,
            ),
          ),
        );
      } else if (mounted) {
        Navigator.pop(context, planId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final chosenCount = _choices.where((c) => c.selected).length;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(context, title: 'خطة مراحل الصيانة'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          mAnchor(
            context,
            icon: Icons.account_tree_rounded,
            title: 'خطة مراحل الصيانة',
            subtitle:
                '${widget.clientName ?? 'عميل'} — أمر صيانة #${widget.maintenanceId}'
                ' — اختر المراحل اللازمة فقط من العشر الثابتة',
            trailing: mMaintenanceBadge(isDark),
          ),
          const SizedBox(height: 12),
          if (_error != null) ...[
            AppError(
              message: _error!,
              retryLabel: 'إخفاء',
              onRetry: () => setState(() => _error = null),
            ),
            const SizedBox(height: 12),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: AppLoading(message: 'جارٍ تحميل اختيارات الخطة…'),
            )
          else ...[
            for (final choice in _choices) ...[
              _stageChoiceCard(isDark, choice),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),
            GoldButton(
              label: _busy
                  ? 'جارٍ إنشاء الخطة…'
                  : 'إنشاء الخطة ($chosenCount ${chosenCount == 1 ? 'مرحلة' : 'مراحل'})',
              icon: Icons.account_tree_rounded,
              onPressed: _busy ? null : _submit,
            ),
          ],
        ],
      ),
    );
  }

  Widget _stageChoiceCard(bool isDark, _StageChoice choice) {
    final textTheme = Theme.of(context).textTheme;
    final gold = AppColors.classicGold(isDark);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            selected: choice.selected,
            label: 'مرحلة ${choice.stageName}',
            child: GestureDetector(
              onTap: () => setState(() => choice.selected = !choice.selected),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.center,
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: choice.selected
                            ? gold.withValues(alpha: isDark ? 0.20 : 0.16)
                            : AppColors.classicInner(isDark),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: choice.selected
                              ? gold.withValues(alpha: 0.55)
                              : AppColors.classicBorder(isDark),
                        ),
                      ),
                      child: Icon(
                        choice.selected
                            ? Icons.check_circle_rounded
                            : Icons.precision_manufacturing_rounded,
                        size: 19,
                        color: choice.selected
                            ? gold
                            : AppColors.classicText2(isDark),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${choice.sortOrder}. ${choice.stageName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Switch(
                      value: choice.selected,
                      activeThumbColor: AppColors.gold,
                      onChanged: (value) =>
                          setState(() => choice.selected = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (choice.selected) ...[
            const SizedBox(height: 12),
            MaintIdDropdown(
              label: 'مسؤول المرحلة',
              value: choice.workerUserId,
              options: _staff,
              hint: 'اختر مسؤول المرحلة',
              onChanged: (value) =>
                  setState(() => choice.workerUserId = value),
            ),
            const SizedBox(height: 12),
            MaintIdDropdown(
              label: 'مسؤول الجودة (غير مسؤول المرحلة)',
              value: choice.qualityUserId,
              options: _staff,
              hint: 'اختر مسؤول الجودة',
              onChanged: (value) =>
                  setState(() => choice.qualityUserId = value),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: MDateField(
                    label: 'البدء المخطط',
                    value: choice.plannedStart,
                    hint: 'اختياري',
                    clearable: true,
                    onChanged: (value) =>
                        setState(() => choice.plannedStart = value),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MDateField(
                    label: 'الانتهاء المخطط',
                    value: choice.plannedEnd,
                    hint: 'اختياري',
                    clearable: true,
                    onChanged: (value) =>
                        setState(() => choice.plannedEnd = value),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
