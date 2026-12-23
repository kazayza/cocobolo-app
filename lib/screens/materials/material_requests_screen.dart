import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/materials_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import 'material_request_detail_screen.dart';
import 'material_request_form_screen.dart';
import 'materials_common.dart';

/// طلبات شراء الخامات — قائمة بحالات بلازور وبلاطات عدّادات
/// حقيقية. الطالب يرى طلبه فقط (مسؤول الإنتاج وغيره)، ومراجعة
/// صلاحية المصنع واعتماد مدير الحسابات يريان الكل. كميات فقط،
/// لا أسعار في أي طلب.
class MaterialRequestsScreen extends StatefulWidget {
  final int userId;
  final String username;
  final String? initialStatus;
  final bool openNewOnStart;
  final Map<String, dynamic>? debugSnapshot;

  const MaterialRequestsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialStatus,
    this.openNewOnStart = false,
    this.debugSnapshot,
  });

  @override
  State<MaterialRequestsScreen> createState() => _MaterialRequestsScreenState();
}

class _MaterialRequestsScreenState extends State<MaterialRequestsScreen> {
  final MaterialsService _service = MaterialsService();

  Map<String, dynamic> _data = {};
  List<Map<String, dynamic>> _allRequests = [];
  String? _status;
  bool _loading = true;
  String? _error;

  static const List<(String?, String)> _filters = [
    (null, 'الكل'),
    ('Draft', 'مسودة'),
    ('PendingFactoryReview', 'بانتظار مراجعة المصنع'),
    ('PendingApproval', 'بانتظار اعتماد الكميات'),
    ('Approved', 'معتمد'),
    ('PartiallyApproved', 'اعتماد جزئي'),
    ('Rejected', 'مرفوض'),
    ('Cancelled', 'ملغي'),
  ];

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  List<Map<String, dynamic>> get _requests => mList(_data['requests']);
  bool get _canCreate => matPerm(_data, 'canCreatePurchaseRequest');

  int _countOf(String? status) => status == null
      ? _allRequests.length
      : _allRequests.where((r) => mStr(r['status']) == status).length;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _allRequests = _requests;
      _loading = false;
    } else {
      _load();
      if (widget.openNewOnStart) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _newRequest());
      }
    }
  }

  Future<void> _load() async {
    if (widget.debugSnapshot != null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getRequests(status: _status),
        _service.getRequests(),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _allRequests = mList(results[1]['requests']);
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

  Future<void> _newRequest() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MaterialRequestFormScreen(
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _openRequest(Map<String, dynamic> request) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MaterialRequestDetailScreen(
          requestId: mInt(request['requestId']),
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.materialsRequests),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'طلبات شراء الخامات',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: _canCreate
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              onPressed: _newRequest,
              icon: const Icon(Icons.add_rounded),
              label: const Text('طلب شراء جديد'),
            )
          : null,
      body: MatListBody(
        loading: _loading,
        error: _error,
        isEmpty: _requests.isEmpty,
        emptyMessage: 'لا توجد طلبات شراء خامات هنا بعد.',
        emptyIcon: Icons.assignment_rounded,
        onRefresh: _load,
        children: [
          mAnchor(
            context,
            icon: Icons.assignment_rounded,
            title: 'طلبات شراء الخامات',
            subtitle: 'خامات المصنع — قبل فاتورة الشراء: طلب ثم مراجعة '
                'المصنع ثم اعتماد الكميات',
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: MStatTile(
                  label: 'الكل',
                  count: _countOf(null),
                  icon: Icons.assignment_rounded,
                  color: AppColors.classicGold(isDark),
                  selected: _status == null,
                  onTap: () {
                    setState(() => _status = null);
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MStatTile(
                  label: 'مراجعة المصنع',
                  count: _countOf('PendingFactoryReview'),
                  icon: Icons.fact_check_rounded,
                  color: AppColors.classicWarning(isDark),
                  selected: _status == 'PendingFactoryReview',
                  onTap: () {
                    setState(() => _status = 'PendingFactoryReview');
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MStatTile(
                  label: 'اعتماد الكميات',
                  count: _countOf('PendingApproval'),
                  icon: Icons.approval_rounded,
                  color: AppColors.classicInfo(isDark),
                  selected: _status == 'PendingApproval',
                  onTap: () {
                    setState(() => _status = 'PendingApproval');
                    _load();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final filter in _filters)
                MChip(
                  label: filter.$2,
                  active: _status == filter.$1,
                  onTap: () {
                    setState(() => _status = filter.$1);
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (final request in _requests) ...[
            MatCard(
              icon: Icons.assignment_rounded,
              title: mStr(request['requestNumber']),
              badge: matRequestStatusBadge(isDark, request['status']),
              lines: [
                mInfoLine(
                  context,
                  isDark,
                  'الجهة الطالبة',
                  mStr(request['requestingDepartment']),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'الطالب',
                  mStr(request['requestedBy']),
                ),
                if (mStr(request['warehouseName']).isNotEmpty)
                  mInfoLine(
                    context,
                    isDark,
                    'مخزن الوجهة',
                    mStr(request['warehouseName']),
                  ),
                mInfoLine(
                  context,
                  isDark,
                  'البنود',
                  '${mInt(request['linesCount'])}',
                ),
                mInfoLine(
                  context,
                  isDark,
                  'المطلوب إجمالًا',
                  mQty(request['requestedTotal']),
                ),
                if (mNum(request['approvedTotal']) > 0)
                  mInfoLine(
                    context,
                    isDark,
                    'المعتمد',
                    mQty(request['approvedTotal']),
                    strong: true,
                  ),
                if (mNum(request['remainingApprovedTotal']) > 0)
                  mInfoLine(
                    context,
                    isDark,
                    'المتبقي القابل للشراء',
                    mQty(request['remainingApprovedTotal']),
                    strong: true,
                  ),
                mInfoLine(
                  context,
                  isDark,
                  'التاريخ',
                  mDate(request['createdAt']),
                ),
              ],
              onTap: () => _openRequest(request),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}
