import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_spec_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'job_spec_file_screen.dart';

/// بحث الجوب أوردر: عملاء لهم منتجات، بالاسم أو الهاتف (بحث
/// الخادم المطبّع عربيًا، حد 30 نتيجة) — مدخل ملف العميل.
class JobSpecSearchScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات البصرية فقط (بلا شبكة).
  final Map<String, dynamic>? debugSnapshot;

  const JobSpecSearchScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<JobSpecSearchScreen> createState() => _JobSpecSearchScreenState();
}

class _JobSpecSearchScreenState extends State<JobSpecSearchScreen> {
  final JobSpecService _service = JobSpecService();
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];
  int _total = 0;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _apply(snapshot);
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _apply(Map<String, dynamic> data) {
    _rows = mList(data['customers']);
    final total = mInt(data['total']);
    _total = total > 0 ? total : _rows.length;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.searchCustomers(search: _search.text.trim());
      if (!mounted) return;
      setState(() {
        _apply(data);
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
        _error = 'تعذر جلب العملاء، تحقق من الاتصال ثم حاول مرة أخرى.';
        _loading = false;
      });
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(context, title: 'الجوب أوردر'),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          children: [
            mAnchor(
              context,
              icon: Icons.assignment_rounded,
              title: 'مواصفات العملاء',
              subtitle: 'ابحث بالاسم أو رقم الهاتف ثم افتح ملف العميل',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: MStatTile(
                    icon: Icons.people_alt_rounded,
                    count: _total,
                    label: 'عميل له منتجات',
                    color: AppColors.classicInfo(isDark),
                    selected: false,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MStatTile(
                    icon: Icons.view_list_rounded,
                    count: _rows.length,
                    label: 'نتيجة معروضة',
                    color: AppColors.gold,
                    selected: false,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            MSearchBar(
              controller: _search,
              hint: 'بحث بالاسم أو رقم الهاتف',
              onChanged: _onSearch,
              onSearch: _load,
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              AppEmpty(
                message: _error!,
                icon: Icons.cloud_off_rounded,
                refreshLabel: 'إعادة المحاولة',
                onRefresh: _load,
              )
            else if (_rows.isEmpty)
              const AppEmpty(
                message: 'لا توجد نتائج مطابقة',
                icon: Icons.search_off_rounded,
              )
            else ...[
              Text(
                _total > _rows.length
                    ? 'تُعرض ${_rows.length} نتيجة من $_total — ضيّق البحث لتصل إلى العميل.'
                    : 'النتائج: ${_rows.length}',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 10),
              for (final row in _rows) ...[
                AppCard(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => JobSpecFileScreen(
                        userId: widget.userId,
                        username: widget.username,
                        partyId: mInt(row['partyId']),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.classicInner(isDark),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(
                            color: AppColors.classicBorder(isDark),
                          ),
                        ),
                        child: Icon(
                          Icons.person_rounded,
                          color: AppColors.classicGold(isDark),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mStr(row['partyName'], 'عميل'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              mStr(row['phone']).isEmpty
                                  ? 'لا يوجد هاتف مسجل'
                                  : mStr(row['phone']),
                              style: textTheme.bodyMedium?.copyWith(
                                color: AppColors.classicText2(isDark),
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusBadge(
                        label: '${mInt(row['productCount'])} منتج',
                        color: AppColors.classicInfo(isDark),
                        icon: Icons.chair_rounded,
                        small: true,
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_left_rounded,
                        color: AppColors.classicText2(isDark),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
