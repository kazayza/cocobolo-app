import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:http/http.dart' as http;

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/design_tokens.dart';
import '../services/permission_service.dart';
import '../services/theme_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/design_kit.dart';
import '../services/manufacturing_service.dart';
import 'client_card_screen.dart';
import 'manufacturing/plan_detail_screen.dart';

int? _gtAsInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim());
  return null;
}

/// التكليفات العامة - مهام إدارية بعيدة عن الفرص البيعية
/// الهدف: تكليف موظف بمهمة عامة مع إشعارات ومتابعة تنفيذ
class GeneralTasksScreen extends StatefulWidget {
  final int userId;
  final String username;
  // إنشاء سريع مربوط مسبقًا بمستند (من شاشات الأعمال) + فتح تكليف بعينه
  // من رابط إشعار عميق — مرآة CreateGeneralTaskDialog و?taskId= في بلازور.
  final String? presetLinkedType;
  final int? presetLinkedId;
  final bool autoOpenCreate;
  final int? initialTaskId;

  const GeneralTasksScreen({
    super.key,
    required this.userId,
    required this.username,
    this.presetLinkedType,
    this.presetLinkedId,
    this.autoOpenCreate = false,
    this.initialTaskId,
  });

  @override
  State<GeneralTasksScreen> createState() => _GeneralTasksScreenState();
}

class _GeneralTasksScreenState extends State<GeneralTasksScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _loadError;

  String _activeTab = 'mine'; // mine | created | all | mentions | completed
  String _statusFilter = 'open'; // open | completed | all
  String _searchText = '';
  final _searchCtrl = TextEditingController();

  List<dynamic> _allTasks = [];
  List<dynamic> _mentions = [];
  List<dynamic> _employees = [];
  List<dynamic> _taskTypes = [];

  int? _selectedAssignedTo;
  String _newPriority = 'Medium';
  int? _newTaskTypeId;
  final _descCtrl = TextEditingController();
  DateTime _dueDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _dueTime = const TimeOfDay(hour: 10, minute: 0);

  // ربط اختياري بمستند — العنوان يُحسم خادميًا عند الحفظ (لا يُرسل عنوان)
  static const List<String> _linkTypes = [
    'Invoice',
    'Delivery',
    'JobOrder',
    'Quotation',
    'Customer',
    'Maintenance',
  ];
  String? _linkType;
  int? _linkId;
  String? _linkCustomerName;
  final _linkIdCtrl = TextEditingController();
  final _linkSearchCtrl = TextEditingController();
  List<dynamic> _linkSearchResults = [];
  bool _initialTaskHandled = false;

  final _perms = PermissionService();
  bool get _isDark => ThemeService().isDarkMode;
  // الإنشاء: الأدوار الثلاثة أو حامل frm_GeneralTasks:Add/Create.
  bool get _canCreateGeneralTasks => _perms.canCreateGeneralTasks;

  // إدارة/عرض كل التكليفات: الأدوار الثلاثة فقط، حتى لا يرى
  // حامل مطالبة الإضافة كل التكليفات.
  bool get _canManageAllGeneralTasks => _perms.canManageAllGeneralTasks;
  int? _currentEmployeeId;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _descCtrl.dispose();
    _linkIdCtrl.dispose();
    _linkSearchCtrl.dispose();
    super.dispose();
  }

  // ── قراءة متسامحة لاستجابات الخادم ومطابقة الهوية ──
  // الخادم قد يرجع القائمة مباشرة أو مغلفة ({data:[...]} أو
  // {data:{items:[...]}} إلخ)، والأرقام قد تأتي نصًا، واسم المنشئ قد
  // يكون الاسم الكامل لا اسم الدخول. أي اختلاف من هؤلاء كان يفرّغ
  // الشاشة رغم وجود التكليفات.
  static List<dynamic>? _extractList(dynamic data) {
    if (data is List) return data;
    if (data is Map) {
      List<dynamic>? empty;
      for (final key in const [
        'data',
        'Data',
        'items',
        'Items',
        'tasks',
        'Tasks',
        'results',
        'Results',
        'records',
        'Records',
      ]) {
        final v = data[key];
        if (v is List && v.isNotEmpty) return v;
        if (v is List) empty ??= v;
        if (v is Map) {
          final nested = _extractList(v);
          if (nested != null && nested.isNotEmpty) return nested;
          empty ??= nested;
        }
      }
      if (empty != null) {
        for (final v in data.values) {
          if (v is List && v.isNotEmpty) return v;
          if (v is Map) {
            final nested = _extractList(v);
            if (nested != null && nested.isNotEmpty) return nested;
          }
        }
        return empty;
      }
    }
    return null;
  }

  static String _normName(dynamic v) => (v?.toString() ?? '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll('إ', 'ا')
      .replaceAll('أ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي');

  Set<String> get _myNames => {
    _normName(widget.username),
    _normName(_perms.username),
    _normName(_perms.fullName),
  }..remove('');

  int? get _myEmployeeId => _currentEmployeeId ?? _perms.employeeId;

  bool _isAssignedToMe(dynamic t) {
    final assignedId = _gtAsInt(
      t['AssignedTo'] ?? t['AssignedToId'] ?? t['EmployeeID'],
    );
    if (assignedId != null && _myEmployeeId != null) {
      return assignedId == _myEmployeeId;
    }
    final name = _normName(t['AssignedToName']);
    return name.isNotEmpty && _myNames.contains(name);
  }

  bool _isCreatedByMe(dynamic t) {
    final creatorId = _gtAsInt(
      t['CreatedById'] ?? t['CreatedByID'] ?? t['CreatorId'],
    );
    if (creatorId != null &&
        (creatorId == widget.userId || creatorId == _myEmployeeId)) {
      return true;
    }
    final name = _normName(t['CreatedBy'] ?? t['CreatedByName']);
    return name.isNotEmpty && _myNames.contains(name);
  }

  static String _statusOf(dynamic t) =>
      (t['Status']?.toString() ?? '').trim().toLowerCase();
  static bool _isCompleted(dynamic t) => const {
    'completed',
    'complete',
    'done',
    'مكتملة',
    'مكتمل',
  }.contains(_statusOf(t));
  static bool _isCancelled(dynamic t) =>
      const {'cancelled', 'canceled', 'ملغاة', 'ملغي'}.contains(_statusOf(t));
  static bool _isOpen(dynamic t) => !_isCompleted(t) && !_isCancelled(t);

  Future<void> _init() async {
    // إنشاء سريع مربوط مسبقًا: الربط مضبوط ونموذج الإنشاء مفتوح من البداية
    if (widget.presetLinkedType != null && widget.presetLinkedId != null) {
      _linkType = widget.presetLinkedType;
      _linkId = widget.presetLinkedId;
      _linkIdCtrl.text = '${widget.presetLinkedId}';
    }
    await Future.wait([
      _loadEmployees(),
      _loadTaskTypes(),
      _loadCurrentEmployee(),
    ]);
    if (_canManageAllGeneralTasks) {
      _activeTab = 'all';
      _statusFilter = 'all';
    }
    await _loadTasks();
    await _loadMentions();
    if (!mounted) return;
    // ورقة الإنشاء أولًا (بالربط المضبوط) ثم تفاصيل رابط الإشعار فوقها،
    // كما كان نموذج الإنشاء مفتوحًا خلف حوار التفاصيل.
    if (widget.autoOpenCreate && _canCreateGeneralTasks) {
      _showCreateSheet();
    }
    _handleInitialTask();
  }

  // رابط الإشعار العميق: فتح تفاصيل التكليف المقصود إن كان ضمن المرئي
  // للمستخدم، وإلا رسالة بلازور الحرفية.
  void _handleInitialTask() {
    if (_initialTaskHandled || widget.initialTaskId == null || !mounted) {
      return;
    }
    _initialTaskHandled = true;
    final id = widget.initialTaskId!;
    dynamic found;
    for (final t in [..._allTasks, ..._mentions]) {
      if (_gtAsInt(t['TaskID']) == id) {
        found = t;
        break;
      }
    }
    if (found != null) {
      _showTaskDetail(found);
    } else {
      _toast('التكليف غير موجود أو لا تملك صلاحية عرضه', ok: false);
    }
  }

  Future<void> _loadMentions() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/tasks/my-mentions'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        final list = _extractList(jsonDecode(res.body));
        if (list != null && mounted) setState(() => _mentions = list);
      }
    } catch (_) {}
  }

  Future<void> _loadCurrentEmployee() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/auth/users/${widget.userId}/employee'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final map = data is Map
            ? (data['data'] is Map ? data['data'] as Map : data)
            : const {};
        _currentEmployeeId = _gtAsInt(
          map['employeeID'] ?? map['employeeId'] ?? map['EmployeeID'],
        );
        if (_currentEmployeeId == null && _canManageAllGeneralTasks) {
          _activeTab = 'all';
        }
      }
    } catch (_) {}
  }

  Future<void> _loadEmployees() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/opportunities/employees'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        _employees = _extractList(jsonDecode(res.body)) ?? _employees;
      }
    } catch (_) {}
  }

  Future<void> _loadTaskTypes() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/opportunities/task-types'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        _taskTypes = _extractList(jsonDecode(res.body)) ?? _taskTypes;
      }
    } catch (_) {}
  }

  Future<void> _loadTasks() async {
    // إعادة الجلب مع وجود بيانات سابقة لا تخفي القائمة خلف مؤشر تحميل؛
    // تبقى ظاهرة حتى تصل النتيجة، وعند الفشل يظهر شريط الخطأ فوقها.
    if (mounted && _allTasks.isEmpty) setState(() => _loading = true);
    String? error;
    List<dynamic>? tasks;
    try {
      // اسم المستخدم قد يحوي مسافات/عربيًا؛ بلا ترميز يصل الخادم اسمًا
      // مشوّهًا فيرجع قائمة فارغة رغم وجود التكليفات.
      final uri = Uri.parse('$baseUrl/api/tasks/general')
          .replace(queryParameters: {'userName': widget.username});
      final res = await http.get(
        uri,
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode != 200) {
        error = 'تعذر تحميل التكليفات (رمز الحالة: ${res.statusCode})';
      } else {
        tasks = _extractList(jsonDecode(res.body));
        if (tasks == null) {
          error = 'تعذر تحميل التكليفات: استجابة غير متوقعة من الخادم';
        }
      }
      // للمخوّلين الذين يرون «كل التكليفات»: إن رجع النطاق باسم
      // المستخدم فارغًا، أعد الجلب بلا نطاق — فقد يكون الخادم يقصر
      // النتيجة على المكلف به وحده فيخفي ما أنشأه لغيره.
      if (error == null &&
          tasks != null &&
          tasks.isEmpty &&
          _canManageAllGeneralTasks) {
        final res2 = await http.get(
          Uri.parse('$baseUrl/api/tasks/general'),
          headers: SessionService.instance.authHeaders,
        );
        if (res2.statusCode == 200) {
          final wider = _extractList(jsonDecode(res2.body));
          if (wider != null && wider.isNotEmpty) tasks = wider;
        }
      }
    } catch (e) {
      debugPrint('load general tasks error $e');
      error = 'تعذر الاتصال بالخادم لتحميل التكليفات';
    }
    if (!mounted) return;
    setState(() {
      if (tasks != null) _allTasks = tasks;
      _loading = false;
      _loadError = error;
      _widenToVisibleTab();
    });
  }

  // إن كان التبويب/الفلتر الحالي فارغًا رغم وجود تكليفات مرجعة وبلا
  // بحث، انتقل لتبويب فيه بيانات حتى لا تبدو الصفحة فارغة. لا يتدخل
  // في اختيار يدوي لاحق لأن البحث/التبويب عندها قصد المستخدم.
  void _widenToVisibleTab() {
    if (_allTasks.isEmpty || _searchText.trim().isNotEmpty) return;
    if (_filteredTasks.isNotEmpty) return;
    // جرّب أولًا إلغاء فلتر الحالة في نفس التبويب
    if (_statusFilter != 'all') {
      final saved = _statusFilter;
      _statusFilter = 'all';
      if (_filteredTasks.isNotEmpty) return;
      _statusFilter = saved;
    }
    for (final tab in const ['created', 'mine', 'all', 'completed']) {
      if (tab == 'all' && !_canManageAllGeneralTasks) continue;
      final savedTab = _activeTab;
      final savedStatus = _statusFilter;
      _activeTab = tab;
      _statusFilter = 'all';
      if (_filteredTasks.isNotEmpty) return;
      _activeTab = savedTab;
      _statusFilter = savedStatus;
    }
  }

  List<dynamic> get _assignedToMe => _allTasks.where(_isAssignedToMe).toList();
  List<dynamic> get _createdByMe => _allTasks.where(_isCreatedByMe).toList();

  // متأخرة في ملخص الهيدر — نفس تعريف الشاشة الأصلية حرفيًا.
  int get _overdueCount => _allTasks
      .where(
        (t) =>
            _isOpen(t) &&
            DateTime.tryParse(t['DueDate']?.toString() ?? '') != null &&
            DateTime.tryParse(t['DueDate'].toString())!
                .isBefore(DateTime.now()),
      )
      .length;

  // «المكتملة» — مرآة إصلاح بلازور في «مهامي»: اجتماع الوارد ∪ الصادر
  // من المكتملة، بلا تكرار (برقم التكليف)، الأحدث إتمامًا أولًا.
  List<dynamic> get _completedUnion {
    final byId = <int, dynamic>{};
    for (final t in [..._assignedToMe, ..._createdByMe]) {
      final id = _gtAsInt(t['TaskID']);
      if (_isCompleted(t) && id != null) {
        byId[id] = t;
      }
    }
    final list = byId.values.toList();
    list.sort((a, b) {
      final da =
          DateTime.tryParse(a['CompletedDate']?.toString() ?? '') ??
          DateTime(1970);
      final db =
          DateTime.tryParse(b['CompletedDate']?.toString() ?? '') ??
          DateTime(1970);
      return db.compareTo(da);
    });
    return list;
  }

  List<dynamic> get _filteredTasks {
    List<dynamic> query;
    switch (_activeTab) {
      case 'created':
        query = _createdByMe;
        break;
      case 'all':
        query = _canManageAllGeneralTasks ? _allTasks : _assignedToMe;
        break;
      case 'mentions':
        query = List<dynamic>.from(_mentions);
        break;
      case 'completed':
        query = _completedUnion;
        break;
      default:
        query = _assignedToMe;
    }
    if (_activeTab == 'mentions' || _activeTab == 'completed') {
      // تبويبا الإشارات والمكتملة لهما ترتيبهما الخاص (الأحدث أولًا) —
      // تُطبق عليهما التصفية النصية فقط دون إعادة الترتيب العامة.
      if (_searchText.trim().isNotEmpty) {
        final s = _searchText.trim().toLowerCase();
        query = query.where((t) {
          final desc = (t['TaskDescription'] ?? '').toString().toLowerCase();
          final assigned = (t['AssignedToName'] ?? '').toString().toLowerCase();
          final created = (t['CreatedBy'] ?? '').toString().toLowerCase();
          return desc.contains(s) ||
              assigned.contains(s) ||
              created.contains(s);
        }).toList();
      }
      return query;
    }

    query = switch (_statusFilter) {
      'completed' => query.where(_isCompleted).toList(),
      'open' => query.where(_isOpen).toList(),
      _ => query,
    };

    if (_searchText.trim().isNotEmpty) {
      final s = _searchText.trim().toLowerCase();
      query = query.where((t) {
        final desc = (t['TaskDescription'] ?? '').toString().toLowerCase();
        final assigned = (t['AssignedToName'] ?? '').toString().toLowerCase();
        final created = (t['CreatedBy'] ?? '').toString().toLowerCase();
        return desc.contains(s) || assigned.contains(s) || created.contains(s);
      }).toList();
    }

    query.sort((a, b) {
      final aCompleted = _isCompleted(a) ? 1 : 0;
      final bCompleted = _isCompleted(b) ? 1 : 0;
      if (aCompleted != bCompleted) return aCompleted - bCompleted;
      final da =
          DateTime.tryParse(a['DueDate']?.toString() ?? '') ?? DateTime.now();
      final db =
          DateTime.tryParse(b['DueDate']?.toString() ?? '') ?? DateTime.now();
      return da.compareTo(db);
    });

    return query;
  }

  void _clearFilters() {
    AppHaptics.selection();
    setState(() {
      _searchText = '';
      _searchCtrl.clear();
      _statusFilter = 'all';
      if (_canManageAllGeneralTasks) _activeTab = 'all';
      _widenToVisibleTab();
    });
  }

  String get _activeTabLabel => switch (_activeTab) {
    'created' => 'المرسلة مني',
    'all' => 'كل التكليفات',
    'mentions' => 'إشاراتي',
    'completed' => 'المكتملة',
    _ => 'المطلوبة مني',
  };
  String get _statusFilterLabel => switch (_statusFilter) {
    'open' => 'المفتوحة',
    'completed' => 'المكتملة',
    _ => 'الكل',
  };

  Future<bool> _saveGeneralTask() async {
    if (_selectedAssignedTo == null || _selectedAssignedTo! <= 0) {
      _toast('اختر الموظف المكلف', ok: false);
      return false;
    }
    if (_descCtrl.text.trim().isEmpty) {
      _toast('اكتب وصف المهمة', ok: false);
      return false;
    }
    var ok = false;
    try {
      final dueDateTime = DateTime(_dueDate.year, _dueDate.month, _dueDate.day);
      final res = await http.post(
        Uri.parse('$baseUrl/api/tasks/general'),
        headers: {
          ...SessionService.instance.authHeaders,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'assignedTo': _selectedAssignedTo,
          'taskTypeId': _newTaskTypeId,
          'taskDescription': _descCtrl.text.trim(),
          'dueDate': dueDateTime.toIso8601String(),
          'dueTime':
              '${_dueTime.hour.toString().padLeft(2, '0')}:${_dueTime.minute.toString().padLeft(2, '0')}',
          'priority': _newPriority,
          'assignmentSource': _perms.role,
          'userName': widget.username,
          // الربط: النوع والرقم فقط — العنوان يحسمه الخادم وقت الحفظ
          if (_linkType != null && _linkId != null)
            'linkedEntityType': _linkType,
          if (_linkType != null && _linkId != null) 'linkedEntityId': _linkId,
        }),
      );
      dynamic data;
      try {
        data = jsonDecode(res.body);
      } catch (_) {
        data = null;
      }
      ok =
          (data is Map && data['success'] == true) ||
          (data == null && (res.statusCode == 200 || res.statusCode == 201));
      _toast(
        (data is Map ? data['message'] : null) ??
            (ok ? 'تم إرسال التكليف' : 'فشل'),
        ok: ok,
      );
      if (ok) {
        _descCtrl.clear();
        _selectedAssignedTo = null;
        _newTaskTypeId = null;
        _linkType = null;
        _linkId = null;
        _linkCustomerName = null;
        _linkIdCtrl.clear();
        _linkSearchCtrl.clear();
        _linkSearchResults = [];
        // التكليف الجديد مُسند لموظف آخر غالبًا، فلا يظهر في تبويب
        // «المطلوبة مني» الافتراضي وتبدو الصفحة فارغة بعد الإنشاء.
        // الانتقال لتبويب «المرسلة مني» مع تصفير البحث وفلتر الحالة
        // يضمن ظهوره فور إعادة الجلب.
        if (mounted) {
          setState(() {
            _activeTab = 'created';
            _statusFilter = 'open';
            _searchText = '';
            _searchCtrl.clear();
          });
        }
        await _loadTasks();
        // إن لم تطابق بيانات الخادم اسم المنشئ مع اسم المستخدم فتبويب
        // «المرسلة مني» يبقى فارغًا رغم وجود التكليف؛ عندها اعرض
        // «كل التكليفات» للمخوّلين حتى لا تختفي النتيجة عن المنشئ.
        if (mounted && _loadError == null && _allTasks.isNotEmpty) {
          setState(_widenToVisibleTab);
        }
      }
    } catch (e) {
      _toast('خطأ: $e', ok: false);
    }
    return ok;
  }

  Future<void> _startTask(int taskId) async {
    final ctrl = TextEditingController();
    final ok = await _promptNotes(
      title: 'بدء تنفيذ المهمة',
      label: 'ماذا ستبدأ؟ *',
      confirmLabel: 'بدء',
      ctrl: ctrl,
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/tasks/$taskId/start'),
        headers: {
          ...SessionService.instance.authHeaders,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'notes': ctrl.text.trim(),
          'userName': widget.username,
        }),
      );
      final data = jsonDecode(res.body);
      _toast(data['message'] ?? 'تم بدء التنفيذ', ok: data['success'] == true);
      if (data['success'] == true) await _loadTasks();
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _completeTask(int taskId) async {
    final ctrl = TextEditingController();
    final ok = await _promptNotes(
      title: 'إتمام تنفيذ المهمة',
      label: 'ماذا تم تنفيذه؟ *',
      confirmLabel: 'تم التنفيذ',
      ctrl: ctrl,
      confirmColor: AppColors.classicSuccess(_isDark),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/tasks/$taskId/complete'),
        headers: {
          ...SessionService.instance.authHeaders,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'notes': ctrl.text.trim(),
          'userName': widget.username,
        }),
      );
      final data = jsonDecode(res.body);
      _toast(data['message'] ?? 'تم الإتمام', ok: data['success'] == true);
      if (data['success'] == true) await _loadTasks();
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  Future<bool?> _promptNotes({
    required String title,
    required String label,
    required String confirmLabel,
    required TextEditingController ctrl,
    Color? confirmColor,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.classicCard(_isDark),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.lg),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: AppType.title,
            color: AppColors.classicText(_isDark),
          ),
        ),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          style: TextStyle(
            fontSize: AppType.body,
            color: AppColors.classicText(_isDark),
          ),
          decoration: _inputDeco(label, Icons.description_rounded),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: confirmColor ?? AppColors.navy,
              foregroundColor: Colors.white,
              side: _isDark
                  ? BorderSide(color: AppColors.gold.withValues(alpha: 0.45))
                  : null,
            ),
            onPressed: () => Navigator.pop(c, true),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(confirmLabel, maxLines: 1),
            ),
          ),
        ],
      ),
    );
  }

  // ── أدوار العارض على تكليف بعينه (مرآة بلازور) ──
  bool _isAssigneeOf(dynamic task) => _isAssignedToMe(task);
  bool _canAdminister(dynamic task) =>
      _canManageAllGeneralTasks || _isCreatedByMe(task);

  String _linkTypeLabel(String? t) => switch (t) {
    'Invoice' => 'فاتورة',
    'Delivery' => 'تسليمة',
    'JobOrder' => 'أمر تشغيل',
    'Quotation' => 'عرض سعر',
    'Customer' => 'عميل',
    'Maintenance' => 'صيانة',
    _ => 'مستند',
  };

  Future<void> _searchLinkCustomers(
    String q,
    void Function(void Function()) setSheet,
  ) async {
    if (q.trim().length < 2) {
      setSheet(() => _linkSearchResults = []);
      return;
    }
    try {
      final res = await http.get(
        Uri.parse(
          '$baseUrl/api/clients/search?q=${Uri.encodeQueryComponent(q.trim())}',
        ),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is List && mounted) {
          setSheet(() => _linkSearchResults = data);
        }
      }
    } catch (_) {}
  }

  Future<String?> _promptReason(String title) async {
    final ctrl = TextEditingController();
    final ok = await _promptNotes(
      title: title,
      label: 'السبب *',
      confirmLabel: 'تأكيد',
      ctrl: ctrl,
    );
    if (ok != true || ctrl.text.trim().isEmpty) return null;
    return ctrl.text.trim();
  }

  Future<bool> _postTaskAction(
    int taskId,
    String action, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/tasks/$taskId/$action'),
        headers: {
          ...SessionService.instance.authHeaders,
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body ?? {}),
      );
      final data = jsonDecode(res.body);
      _toast(data['message'] ?? 'تم', ok: data['success'] == true);
      if (data['success'] == true) {
        await _loadTasks();
        await _loadMentions();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> _acknowledgeTask(dynamic task) async {
    await _postTaskAction(task['TaskID'], 'acknowledge');
  }

  Future<void> _returnTask(dynamic task) async {
    final reason = await _promptReason('إرجاع التكليف');
    if (reason == null) return;
    await _postTaskAction(task['TaskID'], 'return', body: {'reason': reason});
  }

  Future<void> _cancelTask(dynamic task) async {
    final reason = await _promptReason('إلغاء التكليف');
    if (reason == null) return;
    await _postTaskAction(task['TaskID'], 'cancel', body: {'reason': reason});
  }

  void _openLinkedCustomer(dynamic task) {
    final id = task['LinkedEntityId'];
    if (id == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClientCardScreen(
          userId: widget.userId,
          username: widget.username,
          initialPartyId: id as int,
        ),
      ),
    );
  }

  // تكليف النظام المرتبط بمرحلة إنتاج (تنبيه تأخر المرحلة):
  // يفتح خطة المرحلة نفسها بمطابقة رقم المرحلة بصفوف المتابعة.
  Future<void> _openLinkedStage(dynamic task) async {
    final stageId = _gtAsInt(task['LinkedEntityId']);
    if (stageId == null) return;
    try {
      final stages = await ManufacturingService().getStageFollow();
      int? planId;
      for (final stage in stages) {
        if (_gtAsInt(stage['stageId']) == stageId) {
          planId = _gtAsInt(stage['planId']);
          break;
        }
      }
      if (!mounted) return;
      if (planId == null || planId <= 0) {
        _toast('تعذر الوصول إلى خطة المرحلة', ok: false);
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PlanDetailScreen(
            planId: planId!,
            userId: widget.userId,
            username: widget.username,
          ),
        ),
      );
    } catch (_) {
      if (mounted) _toast('تعذر الوصول إلى خطة المرحلة', ok: false);
    }
  }

  void _toast(String msg, {bool ok = true}) {
    AppSnackbar.show(
      context,
      msg,
      type: ok ? AppSnackType.success : AppSnackType.error,
    );
  }

  // ── تاريخ عربي سطر واحد في كل المواضع (أسماء يدوية كمركز المهام،
  // بلا اعتماد على تهيئة locale) ──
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

  String _fmtDate(dynamic v) {
    if (v == null) return '—';
    final dt = DateTime.tryParse(v.toString());
    if (dt == null) return '$v';
    final d = dt.toLocal();
    return '${_weekdays[d.weekday - 1]}، ${d.day} ${_months[d.month - 1]} ${d.year}';
  }

  String _fmtTimeValue(dynamic v) {
    if (v == null) return '';
    final parts = v.toString().split(':');
    if (parts.length < 2) return v.toString();
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1].substring(0, 2).padLeft(2, '0'));
    if (hour == null || minute == null) return v.toString();
    return _fmtClock(hour, minute);
  }

  String _fmtClock(int hour, int minute) {
    final period = hour >= 12 ? 'م' : 'ص';
    final hour12 = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
    return '$hour12:${minute.toString().padLeft(2, '0')} $period';
  }

  String _fmtDateTime(dynamic v) {
    if (v == null) return '';
    final dt = DateTime.tryParse(v.toString());
    if (dt == null) return '$v';
    final d = dt.toLocal();
    return '${_fmtDate(d)} • ${_fmtClock(d.hour, d.minute)}';
  }

  // تنفيذ: تاريخ عربي سطر واحد + وقت إن وُجد
  String _fmtDue(dynamic task) {
    final date = _fmtDate(task['DueDate']);
    final time = _fmtTimeValue(task['DueTime']);
    return time.isEmpty ? date : '$date • $time';
  }

  Color _statusColor(dynamic task) {
    final status = '${task['Status'] ?? ''}';
    if (status == 'Completed') return AppColors.classicSuccess(_isDark);
    if (status == 'In Progress') return AppColors.classicInfo(_isDark);
    final due = DateTime.tryParse(task['DueDate']?.toString() ?? '');
    if (due != null && due.isBefore(DateTime.now()) && status != 'Completed') {
      return AppColors.classicError(_isDark);
    }
    return AppColors.classicWarning(_isDark);
  }

  String _statusText(String? s) => switch (s) {
    'Completed' => 'مكتملة',
    'In Progress' => 'جاري التنفيذ',
    'Cancelled' => 'ملغية',
    _ => 'معلقة',
  };

  Color _priorityColor(String? p) => switch (p) {
    'High' => AppColors.classicError(_isDark),
    'Low' => AppColors.classicInfo(_isDark),
    _ => AppColors.classicWarning(_isDark),
  };

  String _priorityText(String? p) => switch (p) {
    'High' => 'عاجلة',
    'Low' => 'منخفضة',
    _ => 'متوسطة',
  };

  String _sourceText(String? src) {
    final s = (src ?? '').toLowerCase();
    if (s.contains('generalmanager') || s == 'gm') return 'المدير العام';
    if (s.contains('accountmanager')) return 'مدير الحسابات';
    if (s == 'system') return 'النظام';
    if (s.contains('admin')) return 'الإدارة';
    return src ?? 'الإدارة';
  }

  bool _isOverdue(dynamic task) =>
      _isOpen(task) &&
      DateTime.tryParse(task['DueDate']?.toString() ?? '') != null &&
      DateTime.tryParse(task['DueDate'].toString())!.isBefore(DateTime.now());

  String? _textOrNull(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  // ── ورقة سفلية موحدة: مقبض + ترويسة + محتوى منزلق + شريط إجراءات
  // ثابت يبقى فوق لوحة المفاتيح ──
  Future<T?> _showSheet<T>({
    required String title,
    String? subtitle,
    required Widget Function(void Function(void Function()) setSheet) body,
    Widget Function(void Function(void Function()) setSheet)? footer,
  }) {
    AppHaptics.tap();
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.classicCard(_isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, rawSetSheet) {
          // حماية من setState بعد إغلاق الورقة أثناء إجراء جارٍ
          void setSheet(void Function() fn) {
            if (sheetCtx.mounted) rawSetSheet(fn);
          }

          final media = MediaQuery.of(sheetCtx);
          return Directionality(
            textDirection: ui.TextDirection.rtl,
            child: Padding(
              padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: media.size.height * 0.92,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.classicBorder(_isDark),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: AppType.title,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.classicText(_isDark),
                                  ),
                                ),
                                if (subtitle != null)
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: AppType.caption,
                                      color: AppColors.classicText2(_isDark),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'إغلاق',
                            onPressed: () => Navigator.pop(sheetCtx),
                            icon: Icon(
                              Icons.close_rounded,
                              color: AppColors.classicText2(_isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: 2,
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.gold,
                            AppColors.gold.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: body(setSheet),
                      ),
                    ),
                    if (footer != null)
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                        decoration: BoxDecoration(
                          color: AppColors.classicCard(_isDark),
                          border: Border(
                            top: BorderSide(
                              color: AppColors.classicBorder(_isDark),
                            ),
                          ),
                        ),
                        child: footer(setSheet),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ── قائمة اختيار ببحث (موظف/نوع/أولوية/نوع ربط) ──
  Future<_PickResult<T>?> _pickOption<T>({
    required String title,
    required List<_PickOption<T>> options,
    required T? selected,
  }) async {
    var query = '';
    return _showSheet<_PickResult<T>>(
      title: title,
      body: (setSheet) {
        final q = query.trim().toLowerCase();
        final visible = q.isEmpty
            ? options
            : options
                  .where(
                    (o) =>
                        o.label.toLowerCase().contains(q) ||
                        (o.subtitle ?? '').toLowerCase().contains(q),
                  )
                  .toList();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              autofocus: false,
              onChanged: (v) => setSheet(() => query = v),
              style: TextStyle(
                fontSize: AppType.body,
                color: AppColors.classicText(_isDark),
              ),
              decoration: _inputDeco('بحث...', Icons.search_rounded),
            ),
            const SizedBox(height: 10),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  'لا توجد نتائج مطابقة',
                  style: TextStyle(
                    fontSize: AppType.caption,
                    color: AppColors.classicText2(_isDark),
                  ),
                ),
              )
            else
              ...visible.map((o) {
                final isSel = o.value == selected;
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.all(AppRadius.sm),
                  ),
                  tileColor: isSel
                      ? AppColors.gold.withValues(alpha: _isDark ? 0.18 : 0.12)
                      : null,
                  title: Text(
                    o.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppType.body,
                      fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                      color: AppColors.classicText(_isDark),
                    ),
                  ),
                  subtitle: o.subtitle == null
                      ? null
                      : Text(
                          o.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppType.caption,
                            color: AppColors.classicText2(_isDark),
                          ),
                        ),
                  trailing: isSel
                      ? Icon(
                          Icons.check_circle_rounded,
                          size: 19,
                          color: AppColors.classicGold(_isDark),
                        )
                      : null,
                  onTap: () {
                    AppHaptics.selection();
                    Navigator.pop(context, _PickResult<T>(o.value));
                  },
                );
              }),
          ],
        );
      },
    );
  }

  Widget _pickerField({
    required String label,
    required String valueText,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.sm),
      child: InputDecorator(
        decoration: _inputDeco(label, icon).copyWith(
          suffixIcon: Icon(
            Icons.expand_more_rounded,
            size: 19,
            color: AppColors.classicGold(_isDark),
          ),
        ),
        child: Text(
          valueText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: AppType.body,
            color: AppColors.classicText(_isDark),
          ),
        ),
      ),
    );
  }

  String _employeeName(int? id) {
    for (final e in _employees) {
      if ((e['EmployeeID'] ?? e['EmployeeId']) == id) {
        return '${e['FullName'] ?? ''}';
      }
    }
    return 'اختر الموظف';
  }

  String _taskTypeName(int? id) {
    if (id == null) return '—';
    for (final tt in _taskTypes) {
      if ((tt['TaskTypeID'] ?? tt['TaskTypeId']) == id) {
        return '${tt['TaskTypeNameAr'] ?? tt['TaskTypeName'] ?? ''}';
      }
    }
    return '—';
  }

  List<_PickOption<int>> get _employeeOptions => _employees
      .map(
        (e) => _PickOption<int>(
          _gtAsInt(e['EmployeeID'] ?? e['EmployeeId']),
          '${e['FullName'] ?? ''}',
        ),
      )
      .toList();

  List<_PickOption<int>> get _taskTypeOptions => [
    const _PickOption<int>(null, '—'),
    ..._taskTypes.map(
      (tt) => _PickOption<int>(
        _gtAsInt(tt['TaskTypeID'] ?? tt['TaskTypeId']),
        '${tt['TaskTypeNameAr'] ?? tt['TaskTypeName'] ?? ''}',
      ),
    ),
  ];

  List<_PickOption<String>> get _priorityOptions => const [
    _PickOption<String>('High', 'عاجلة'),
    _PickOption<String>('Medium', 'متوسطة'),
    _PickOption<String>('Low', 'منخفضة'),
  ];

  List<_PickOption<String>> get _linkTypeOptions => [
    const _PickOption<String>(null, '— بدون ربط —'),
    ..._linkTypes.map((t) => _PickOption<String>(t, _linkTypeLabel(t))),
  ];

  Widget _formSection(String title, IconData icon, List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_isDark).withValues(alpha: 0.55),
        borderRadius: AppRadius.all(AppRadius.lg),
        border: Border.all(color: AppColors.classicBorder(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: AppColors.classicGold(_isDark),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 17, color: AppColors.classicGold(_isDark)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppType.body,
                    fontWeight: FontWeight.w800,
                    color: AppColors.classicText(_isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  // منتقي الربط في نموذج الإنشاء: نوع + (بحث عميل بالاسم/الهاتف للعملاء،
  // أو رقم مستند لغيرهم يحسم الخادم عنوانه وقت الحفظ)
  Widget _buildLinkPicker(void Function(void Function()) setSheet) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pickerField(
          label: 'ربط بمستند (اختياري)',
          valueText: _linkType == null
              ? '— بدون ربط —'
              : _linkTypeLabel(_linkType),
          icon: Icons.link_rounded,
          onTap: () async {
            final r = await _pickOption<String>(
              title: 'ربط بمستند (اختياري)',
              options: _linkTypeOptions,
              selected: _linkType,
            );
            if (r == null) return;
            setSheet(() {
              _linkType = r.value;
              _linkId = null;
              _linkCustomerName = null;
              _linkIdCtrl.clear();
              _linkSearchResults = [];
            });
          },
        ),
        if (_linkType == 'Customer') ...[
          const SizedBox(height: 10),
          TextField(
            controller: _linkSearchCtrl,
            style: TextStyle(
              fontSize: AppType.body,
              color: AppColors.classicText(_isDark),
            ),
            decoration: _inputDeco(
              'بحث العميل بالاسم أو الهاتف',
              Icons.search_rounded,
            ),
            onChanged: (q) => _searchLinkCustomers(q, setSheet),
          ),
          if (_linkId != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: _chip(
                AppColors.classicGold(_isDark),
                'العميل المختار: ${_linkCustomerName ?? '#$_linkId'}',
                Icons.person_rounded,
              ),
            ),
          ..._linkSearchResults
              .take(5)
              .map(
                (c) => ListTile(
                  dense: true,
                  title: Text(
                    c['PartyName'] ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppType.caption,
                      color: AppColors.classicText(_isDark),
                    ),
                  ),
                  subtitle: Text(
                    '${c['Phone'] ?? ''}',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      color: AppColors.classicText2(_isDark),
                    ),
                  ),
                  onTap: () => setSheet(() {
                    _linkId = c['PartyID'];
                    _linkCustomerName = c['PartyName'];
                    _linkSearchResults = [];
                  }),
                ),
              ),
        ] else if (_linkType != null) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _linkIdCtrl,
            keyboardType: TextInputType.number,
            style: TextStyle(
              fontSize: AppType.body,
              color: AppColors.classicText(_isDark),
            ),
            decoration: _inputDeco(
              'رقم ${_linkTypeLabel(_linkType)}',
              Icons.numbers_rounded,
            ),
            onChanged: (v) => _linkId = int.tryParse(v.trim()),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'يتحقق الخادم من المستند ويحسم عنوانه عند الحفظ',
              style: TextStyle(
                fontSize: AppType.micro,
                color: AppColors.classicText2(_isDark),
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ── ورقة إنشاء تكليف جديد ──
  Future<void> _showCreateSheet() async {
    if (!_canCreateGeneralTasks) return;
    var savingCreate = false;
    await _showSheet<void>(
      title: 'إرسال تكليف عام جديد',
      body: (setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _formSection('بيانات التكليف', Icons.assignment_rounded, [
            _pickerField(
              label: 'الموظف المكلف *',
              valueText: _employeeName(_selectedAssignedTo),
              icon: Icons.person_rounded,
              onTap: () async {
                final r = await _pickOption<int>(
                  title: 'الموظف المكلف *',
                  options: _employeeOptions,
                  selected: _selectedAssignedTo,
                );
                if (r != null) {
                  setSheet(() => _selectedAssignedTo = r.value);
                }
              },
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _pickerField(
                    label: 'نوع المهمة',
                    valueText: _taskTypeName(_newTaskTypeId),
                    icon: Icons.category_rounded,
                    onTap: () async {
                      final r = await _pickOption<int>(
                        title: 'نوع المهمة',
                        options: _taskTypeOptions,
                        selected: _newTaskTypeId,
                      );
                      if (r != null) {
                        setSheet(() => _newTaskTypeId = r.value);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _pickerField(
                    label: 'الأولوية',
                    valueText: _priorityText(_newPriority),
                    icon: Icons.flag_rounded,
                    onTap: () async {
                      final r = await _pickOption<String>(
                        title: 'الأولوية',
                        options: _priorityOptions,
                        selected: _newPriority,
                      );
                      if (r != null) {
                        setSheet(() => _newPriority = r.value ?? 'Medium');
                      }
                    },
                  ),
                ),
              ],
            ),
          ]),
          const SizedBox(height: 12),
          _formSection('وصف المهمة', Icons.description_rounded, [
            TextField(
              controller: _descCtrl,
              maxLines: 3,
              style: TextStyle(
                fontSize: AppType.body,
                color: AppColors.classicText(_isDark),
              ),
              decoration: _inputDeco('وصف المهمة *', Icons.description_rounded),
            ),
          ]),
          const SizedBox(height: 12),
          _formSection('موعد التنفيذ', Icons.event_rounded, [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _pickerField(
                    label: 'تاريخ التنفيذ',
                    valueText: _fmtDate(_dueDate),
                    icon: Icons.calendar_today_rounded,
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _dueDate,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (d != null) setSheet(() => _dueDate = d);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: _pickerField(
                    label: 'الوقت',
                    valueText: _fmtClock(_dueTime.hour, _dueTime.minute),
                    icon: Icons.access_time_rounded,
                    onTap: () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: _dueTime,
                      );
                      if (t != null) setSheet(() => _dueTime = t);
                    },
                  ),
                ),
              ],
            ),
          ]),
          const SizedBox(height: 12),
          _formSection('ربط بمستند', Icons.link_rounded, [
            _buildLinkPicker(setSheet),
          ]),
        ],
      ),
      footer: (setSheet) => Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.classicText(_isDark),
                side: BorderSide(color: AppColors.classicBorder(_isDark)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.md),
                ),
              ),
              onPressed: savingCreate
                  ? null
                  : () {
                      AppHaptics.tap();
                      Navigator.pop(context);
                    },
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('إلغاء', maxLines: 1),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.md),
                ),
              ),
              onPressed: savingCreate
                  ? null
                  : () async {
                      AppHaptics.tap();
                      setSheet(() => savingCreate = true);
                      final ok = await _saveGeneralTask();
                      if (!mounted) return;
                      if (ok) {
                        Navigator.pop(context);
                      } else {
                        setSheet(() => savingCreate = false);
                      }
                    },
              icon: savingCreate
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.navy,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    savingCreate ? 'جاري الإرسال...' : 'إرسال التكليف',
                    maxLines: 1,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── ورقة تعديل/إعادة إسناد كاملة — للمنشئ أو مدير فقط (الخادم يحرس
  // أيضًا): المكلف/النوع/الوصف/الأولوية/التاريخ/الربط عبر PUT /:id.
  // تبقى الورقة مفتوحة عند فشل الحفظ حتى لا يضيع الإدخال. ──
  Future<void> _showEditTask(dynamic task) async {
    int? assignedTo = _gtAsInt(task['AssignedTo']);
    int? typeId = _gtAsInt(task['TaskTypeID']);
    String priority = switch (task['Priority']) {
      'High' => 'High',
      'Low' => 'Low',
      _ => 'Medium',
    };
    final descCtrl = TextEditingController(
      text: task['TaskDescription']?.toString() ?? '',
    );
    DateTime dueDate =
        DateTime.tryParse(task['DueDate']?.toString() ?? '') ??
        DateTime.now().add(const Duration(days: 1));
    String? linkType = task['LinkedEntityType']?.toString();
    final linkIdCtrl = TextEditingController(
      text: task['LinkedEntityId']?.toString() ?? '',
    );
    var savingEdit = false;

    await _showSheet<void>(
      title: 'تعديل التكليف',
      body: (setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _formSection('بيانات التكليف', Icons.assignment_rounded, [
            _pickerField(
              label: 'الموظف المكلف *',
              valueText: _employeeName(assignedTo),
              icon: Icons.person_rounded,
              onTap: () async {
                final r = await _pickOption<int>(
                  title: 'الموظف المكلف *',
                  options: _employeeOptions,
                  selected: assignedTo,
                );
                if (r != null) setSheet(() => assignedTo = r.value);
              },
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _pickerField(
                    label: 'نوع المهمة',
                    valueText: _taskTypeName(typeId),
                    icon: Icons.category_rounded,
                    onTap: () async {
                      final r = await _pickOption<int>(
                        title: 'نوع المهمة',
                        options: _taskTypeOptions,
                        selected: typeId,
                      );
                      if (r != null) setSheet(() => typeId = r.value);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _pickerField(
                    label: 'الأولوية',
                    valueText: _priorityText(priority),
                    icon: Icons.flag_rounded,
                    onTap: () async {
                      final r = await _pickOption<String>(
                        title: 'الأولوية',
                        options: _priorityOptions,
                        selected: priority,
                      );
                      if (r != null) {
                        setSheet(() => priority = r.value ?? 'Medium');
                      }
                    },
                  ),
                ),
              ],
            ),
          ]),
          const SizedBox(height: 12),
          _formSection('وصف المهمة', Icons.description_rounded, [
            TextField(
              controller: descCtrl,
              maxLines: 3,
              style: TextStyle(
                fontSize: AppType.body,
                color: AppColors.classicText(_isDark),
              ),
              decoration: _inputDeco('وصف المهمة *', Icons.description_rounded),
            ),
          ]),
          const SizedBox(height: 12),
          _formSection('موعد التنفيذ', Icons.event_rounded, [
            _pickerField(
              label: 'تاريخ التنفيذ',
              valueText: _fmtDate(dueDate),
              icon: Icons.calendar_today_rounded,
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: dueDate,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (d != null) setSheet(() => dueDate = d);
              },
            ),
          ]),
          const SizedBox(height: 12),
          _formSection('ربط بمستند', Icons.link_rounded, [
            _pickerField(
              label: 'ربط بمستند',
              valueText: linkType == null
                  ? '— بدون ربط —'
                  : _linkTypeLabel(linkType),
              icon: Icons.link_rounded,
              onTap: () async {
                final r = await _pickOption<String>(
                  title: 'ربط بمستند',
                  options: _linkTypeOptions,
                  selected: linkType,
                );
                if (r != null) setSheet(() => linkType = r.value);
              },
            ),
            if (linkType != null) ...[
              const SizedBox(height: 10),
              TextField(
                controller: linkIdCtrl,
                keyboardType: TextInputType.number,
                style: TextStyle(
                  fontSize: AppType.body,
                  color: AppColors.classicText(_isDark),
                ),
                decoration: _inputDeco(
                  'رقم ${_linkTypeLabel(linkType)}',
                  Icons.numbers_rounded,
                ),
              ),
            ],
          ]),
        ],
      ),
      footer: (setSheet) => Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.classicText(_isDark),
                side: BorderSide(color: AppColors.classicBorder(_isDark)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.md),
                ),
              ),
              onPressed: savingEdit
                  ? null
                  : () {
                      AppHaptics.tap();
                      Navigator.pop(context);
                    },
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('إلغاء', maxLines: 1),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.md),
                ),
              ),
              onPressed: savingEdit
                  ? null
                  : () async {
                      AppHaptics.tap();
                      if (assignedTo == null || descCtrl.text.trim().isEmpty) {
                        _toast('اختر الموظف واكتب وصف المهمة', ok: false);
                        return;
                      }
                      setSheet(() => savingEdit = true);
                      var ok = false;
                      try {
                        final res = await http.put(
                          Uri.parse('$baseUrl/api/tasks/${task['TaskID']}'),
                          headers: {
                            ...SessionService.instance.authHeaders,
                            'Content-Type': 'application/json',
                          },
                          body: jsonEncode({
                            'assignedTo': assignedTo,
                            'taskTypeId': typeId,
                            'taskDescription': descCtrl.text.trim(),
                            'dueDate': DateTime(
                              dueDate.year,
                              dueDate.month,
                              dueDate.day,
                            ).toIso8601String(),
                            'priority': priority,
                            'linkedEntityType': linkType,
                            'linkedEntityId': linkType == null
                                ? null
                                : int.tryParse(linkIdCtrl.text.trim()),
                          }),
                        );
                        final data = jsonDecode(res.body);
                        ok = data['success'] == true;
                        _toast(
                          data['message'] ?? 'تم التعديل',
                          ok: data['success'] == true,
                        );
                        if (ok) await _loadTasks();
                      } catch (_) {}
                      if (!mounted) return;
                      if (ok) {
                        Navigator.pop(context);
                      } else {
                        setSheet(() => savingEdit = false);
                      }
                    },
              icon: savingEdit
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.navy,
                      ),
                    )
                  : const Icon(Icons.check_rounded, size: 18),
              label: Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    savingEdit ? 'جاري الحفظ...' : 'حفظ',
                    maxLines: 1,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── شبكة كل البيانات: عمودان موسومان والفارغ مخفي؛ عمود واحد عند
  // الضيق أو خط كبير ──
  List<_InfoCell> _taskCells(dynamic task) {
    final cells = <_InfoCell>[];
    void add(IconData icon, String label, String? value, {bool wide = false}) {
      if (value == null || value.trim().isEmpty) return;
      cells.add(_InfoCell(icon, label, value, wide: wide));
    }

    add(
      Icons.badge_rounded,
      'المكلف',
      _textOrNull(task['AssignedToName']) ?? 'غير محدد',
    );
    add(Icons.person_outline_rounded, 'المنشئ', _textOrNull(task['CreatedBy']));
    add(Icons.event_rounded, 'التنفيذ', _fmtDue(task));
    add(
      Icons.category_rounded,
      'النوع',
      _textOrNull(task['TaskTypeNameAr']) ?? _textOrNull(task['TaskTypeName']),
    );
    if (_textOrNull(task['AssignmentSource']) != null) {
      add(
        Icons.send_rounded,
        'المصدر',
        _sourceText(task['AssignmentSource']?.toString()),
      );
    }
    add(
      Icons.link_rounded,
      'المستند المرتبط',
      _textOrNull(task['LinkedEntityTitle']),
      wide: true,
    );
    if (task['AcknowledgedAt'] != null) {
      final by = _textOrNull(task['AcknowledgedBy']);
      add(
        Icons.visibility_rounded,
        'الاستلام',
        by == null
            ? _fmtDateTime(task['AcknowledgedAt'])
            : '$by • ${_fmtDateTime(task['AcknowledgedAt'])}',
        wide: true,
      );
    }
    add(
      Icons.play_arrow_rounded,
      'ملاحظات البدء',
      _textOrNull(task['StartNotes']),
      wide: true,
    );
    add(
      Icons.check_rounded,
      'ملاحظات الإتمام',
      _textOrNull(task['CompletionNotes']),
      wide: true,
    );
    add(
      Icons.undo_rounded,
      'سبب الإرجاع',
      _textOrNull(task['ReturnReason']),
      wide: true,
    );
    add(
      Icons.block_rounded,
      'سبب الإلغاء',
      _textOrNull(task['CancellationReason']),
      wide: true,
    );
    return cells;
  }

  Widget _infoGrid(dynamic task, {bool linkedTappable = false}) {
    final cells = _taskCells(task);
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final single = constraints.maxWidth < 340 || scale > 1.3;
        final rows = <Widget>[];
        var i = 0;
        while (i < cells.length) {
          final cell = cells[i];
          if (single ||
              cell.wide ||
              i + 1 >= cells.length ||
              cells[i + 1].wide) {
            rows.add(_infoCellWidget(task, cell, linkedTappable));
            i += 1;
          } else {
            rows.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _infoCellWidget(task, cell, linkedTappable)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _infoCellWidget(task, cells[i + 1], linkedTappable),
                  ),
                ],
              ),
            );
            i += 2;
          }
          if (i < cells.length) rows.add(const SizedBox(height: 8));
        }
        return Column(children: rows);
      },
    );
  }

  Widget _infoCellWidget(dynamic task, _InfoCell cell, bool linkedTappable) {
    final isLinked = cell.label == 'المستند المرتبط';
    final content = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isLinked
            ? AppColors.gold.withValues(alpha: _isDark ? 0.16 : 0.10)
            : AppColors.classicInner(_isDark).withValues(alpha: 0.55),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(
          color: isLinked
              ? AppColors.gold.withValues(alpha: 0.45)
              : AppColors.classicBorder(_isDark),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(cell.icon, size: 14, color: AppColors.classicGold(_isDark)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  cell.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppType.micro,
                    fontWeight: FontWeight.w700,
                    color: AppColors.classicText2(_isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            cell.value,
            style: TextStyle(
              fontSize: AppType.caption,
              fontWeight: FontWeight.w700,
              height: 1.45,
              color: AppColors.classicText(_isDark),
            ),
          ),
        ],
      ),
    );
    if (isLinked && task['LinkedEntityType'] == 'ProductionStage') {
      return InkWell(
        onTap: () {
          AppHaptics.tap();
          _openLinkedStage(task);
        },
        borderRadius: AppRadius.all(AppRadius.sm),
        child: content,
      );
    }
    if (isLinked && task['LinkedEntityType'] == 'Customer') {
      return InkWell(
        onTap: () {
          AppHaptics.tap();
          _openLinkedCustomer(task);
        },
        borderRadius: AppRadius.all(AppRadius.sm),
        child: content,
      );
    }
    if (isLinked && linkedTappable) {
      return InkWell(
        onTap: () {
          AppHaptics.tap();
          _showTaskDetail(task);
        },
        borderRadius: AppRadius.all(AppRadius.sm),
        child: content,
      );
    }
    return content;
  }

  // ── إجراءات المكلف: صف متساوٍ بأسماء ظاهرة تصغّر ولا تُقص، بنفس
  // شروط ظهورها في حوار التفاصيل الأصلي ──
  List<Widget> _assigneeActions(
    dynamic task, {
    required String completeLabel,
    required Future<void> Function(Future<void> Function()) run,
  }) {
    final status = '${task['Status'] ?? ''}';
    final isOpen = status != 'Completed' && status != 'Cancelled';
    if (!_isAssigneeOf(task) || !isOpen) return const [];
    return [
      if (task['AcknowledgedAt'] == null)
        _actionButton(
          label: 'استلام',
          icon: Icons.visibility_rounded,
          color: AppColors.classicGold(_isDark),
          filled: true,
          onTap: () => run(() => _acknowledgeTask(task)),
        ),
      if (status == 'Pending')
        _actionButton(
          label: 'بدء التنفيذ',
          icon: Icons.play_arrow_rounded,
          color: AppColors.classicInfo(_isDark),
          onTap: () => run(() => _startTask(task['TaskID'])),
        ),
      _actionButton(
        label: completeLabel,
        icon: Icons.check_rounded,
        color: AppColors.classicSuccess(_isDark),
        filled: task['AcknowledgedAt'] != null && status != 'Pending',
        onTap: () => run(() => _completeTask(task['TaskID'])),
      ),
      _actionButton(
        label: 'إرجاع',
        icon: Icons.undo_rounded,
        color: AppColors.classicWarning(_isDark),
        onTap: () => run(() => _returnTask(task)),
      ),
    ];
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    final fg = filled
        ? (color == AppColors.classicGold(_isDark)
              ? AppColors.navy
              : Colors.white)
        : color;
    return Material(
      color: filled
          ? (color == AppColors.classicGold(_isDark) ? AppColors.gold : color)
          : color.withValues(alpha: _isDark ? 0.16 : 0.08),
      borderRadius: AppRadius.all(AppRadius.md),
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        borderRadius: AppRadius.all(AppRadius.md),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: AppRadius.all(AppRadius.md),
            border: filled
                ? null
                : Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 5),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: AppType.caption,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _equalActionRow(List<Widget> actions) {
    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: actions[i]),
        ],
      ],
    );
  }

  // ── ورقة التفاصيل المنظمة: مسار حالة + كل البيانات + نقاش ومناداة،
  // والإجراءات ثابتة أسفلها ──
  Future<void> _showTaskDetail(dynamic task) async {
    await _showSheet<void>(
      title: 'تفاصيل التكليف',
      body: (setSheet) {
        dynamic current = task;
        for (final t in _allTasks) {
          if (t['TaskID'] == task['TaskID']) current = t;
        }
        final status = '${current['Status'] ?? ''}';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge(
                  label: _statusText(status),
                  color: _statusColor(current),
                ),
                StatusBadge(
                  label: 'أولوية ${_priorityText(current['Priority'])}',
                  color: _priorityColor(current['Priority']),
                  icon: Icons.flag_rounded,
                ),
                if (_isOverdue(current))
                  StatusBadge(
                    label: 'متأخرة',
                    color: AppColors.classicError(_isDark),
                    icon: Icons.schedule_rounded,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${current['TaskDescription'] ?? ''}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: AppType.body,
                height: 1.55,
                color: AppColors.classicText(_isDark),
              ),
            ),
            const SizedBox(height: 16),
            _sheetSectionTitle('مسار الحالة', Icons.history_rounded),
            const SizedBox(height: 10),
            _statusTimeline(current),
            const SizedBox(height: 16),
            _sheetSectionTitle('بيانات التكليف', Icons.assignment_rounded),
            const SizedBox(height: 10),
            _infoGrid(current),
            const SizedBox(height: 16),
            Divider(height: 1, color: AppColors.classicBorder(_isDark)),
            const SizedBox(height: 14),
            _TaskThread(
              key: ValueKey('thread-${current['TaskID']}'),
              taskId: _gtAsInt(current['TaskID']) ?? 0,
              employees: _employees,
              currentUsername: widget.username,
            ),
          ],
        );
      },
      footer: (setSheet) {
        dynamic current = task;
        for (final t in _allTasks) {
          if (t['TaskID'] == task['TaskID']) current = t;
        }
        final status = '${current['Status'] ?? ''}';
        final isOpen = status != 'Completed' && status != 'Cancelled';
        final canAdmin = _canAdminister(current);
        Future<void> run(Future<void> Function() fn) async {
          await fn();
          setSheet(() {});
        }

        final assignee = _assigneeActions(
          current,
          completeLabel: 'تم التنفيذ',
          run: run,
        );
        final admin = <Widget>[
          if (canAdmin && isOpen)
            _actionButton(
              label: 'تعديل',
              icon: Icons.edit_rounded,
              color: AppColors.classicGold(_isDark),
              onTap: () async {
                Navigator.pop(context);
                await _showEditTask(current);
              },
            ),
          if (canAdmin && isOpen)
            _actionButton(
              label: 'إلغاء',
              icon: Icons.block_rounded,
              color: AppColors.classicError(_isDark),
              onTap: () => run(() => _cancelTask(current)),
            ),
        ];
        if (assignee.isEmpty && admin.isEmpty) {
          return SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.classicText(_isDark),
                side: BorderSide(color: AppColors.classicBorder(_isDark)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.md),
                ),
              ),
              onPressed: () => Navigator.pop(context),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('إغلاق', maxLines: 1),
              ),
            ),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (assignee.isNotEmpty) _equalActionRow(assignee),
            if (assignee.isNotEmpty && admin.isNotEmpty)
              const SizedBox(height: 8),
            if (admin.isNotEmpty) _equalActionRow(admin),
          ],
        );
      },
    );
  }

  Widget _sheetSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: AppColors.classicGold(_isDark),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Icon(icon, size: 17, color: AppColors.classicGold(_isDark)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppType.body,
              fontWeight: FontWeight.w900,
              color: AppColors.classicText(_isDark),
            ),
          ),
        ),
      ],
    );
  }

  // خط زمني من البيانات الموجودة فقط: إنشاء/استلام/بدء/إتمام أو إلغاء
  Widget _statusTimeline(dynamic task) {
    final status = '${task['Status'] ?? ''}';
    final cancelled = status == 'Cancelled';
    final completed = status == 'Completed';
    final started = status == 'In Progress' || completed;
    final acked = task['AcknowledgedAt'] != null;
    final steps = <_TimelineStep>[
      _TimelineStep(
        'تم الإنشاء',
        _textOrNull(task['CreatedBy']) ?? '—',
        done: true,
      ),
      _TimelineStep(
        acked ? 'تم الاستلام' : 'الاستلام',
        acked
            ? [
                if (_textOrNull(task['AcknowledgedBy']) != null)
                  _textOrNull(task['AcknowledgedBy'])!,
                _fmtDateTime(task['AcknowledgedAt']),
              ].join(' • ')
            : 'بانتظار الاستلام',
        done: acked,
        current: !acked && !cancelled && !completed,
      ),
      _TimelineStep(
        started ? 'قيد التنفيذ' : 'بدء التنفيذ',
        _textOrNull(task['StartNotes']) ??
            (started ? 'بدأ التنفيذ' : 'لم يبدأ بعد'),
        done: started,
        current: status == 'Pending' && acked,
      ),
      if (cancelled)
        _TimelineStep(
          'ملغية',
          _textOrNull(task['CancellationReason']) ?? '—',
          done: true,
          error: true,
        )
      else
        _TimelineStep(
          'مكتملة',
          completed
              ? [
                  if (task['CompletedDate'] != null)
                    _fmtDateTime(task['CompletedDate']),
                  if (_textOrNull(task['CompletionNotes']) != null)
                    _textOrNull(task['CompletionNotes'])!,
                ].join(' • ')
              : '—',
          done: completed,
          current: status == 'In Progress',
        ),
    ];
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _timelineRow(steps[i], i + 1, i == steps.length - 1),
      ],
    );
  }

  Widget _timelineRow(_TimelineStep step, int number, bool last) {
    final color = step.error
        ? AppColors.classicError(_isDark)
        : step.done
        ? AppColors.classicSuccess(_isDark)
        : step.current
        ? AppColors.classicGold(_isDark)
        : AppColors.classicHint(_isDark);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: step.done || step.current
                    ? color.withValues(alpha: _isDark ? 0.22 : 0.14)
                    : AppColors.classicInner(_isDark),
                shape: BoxShape.circle,
                border: Border.all(color: color),
              ),
              child: Center(
                child: step.done
                    ? Icon(Icons.check_rounded, size: 15, color: color)
                    : Text(
                        '$number',
                        style: TextStyle(
                          fontSize: AppType.micro,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
              ),
            ),
            if (!last)
              Container(
                width: 2,
                height: 30,
                color: AppColors.classicBorder(_isDark),
              ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 14, top: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppType.body,
                    fontWeight: FontWeight.w800,
                    color: AppColors.classicText(_isDark),
                  ),
                ),
                if (step.subtitle.trim().isNotEmpty)
                  Text(
                    step.subtitle,
                    style: TextStyle(
                      fontSize: AppType.caption,
                      height: 1.45,
                      color: AppColors.classicText2(_isDark),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tasks = _filteredTasks;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'crm/general-tasks'),
        backgroundColor: AppColors.classicBg(_isDark),
        body: Stack(
          children: [
            CustomScrollView(
              slivers: [
                SliverAppBar(
                  pinned: true,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  toolbarHeight: 60,
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  leading: const AppDrawerMenuButton(),
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'التكليفات العامة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        'مهام إدارية للموظفين مع متابعة تنفيذ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontWeight: FontWeight.w500,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      tooltip: 'تحديث',
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: _loading
                          ? null
                          : () {
                              AppHaptics.tap();
                              _loadTasks();
                            },
                    ),
                  ],
                ),
                SliverToBoxAdapter(child: _buildHeader()),
                SliverToBoxAdapter(child: _buildTabsSearchChips()),
                if (_loading)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: AppLoading(),
                    ),
                  )
                else if (_loadError != null && _allTasks.isEmpty)
                  SliverToBoxAdapter(child: _errorState())
                else if (tasks.isEmpty)
                  SliverToBoxAdapter(child: _emptyState())
                else
                  // بنية الأصل على main حرفيًا: كروت في Column داخل
                  // SliverToBoxAdapter، بلا SliverList ولا حركة إخفاء.
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 110),
                      child: Column(
                        children: [
                          for (final task in tasks) _buildTaskCard(task),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (_busy) const AppBusyOverlay(),
          ],
        ),
        floatingActionButton: _canCreateGeneralTasks
            ? FloatingActionButton.extended(
                onPressed: _showCreateSheet,
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                icon: const Icon(Icons.add_task_rounded),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'تكليف جديد',
                    maxLines: 1,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  // هيدر كحلي مدمج متدرج بخط ذهبي وملخص متناسق في صف واحد
  Widget _buildHeader() {
    final summary = <(IconData, String, int, Color)>[
      (
        Icons.assignment_rounded,
        'إجمالي',
        _allTasks.length,
        AppColors.goldLight,
      ),
      (
        Icons.assignment_ind_rounded,
        'مطلوبة مني',
        _assignedToMe.length,
        AppColors.goldLight,
      ),
      (
        Icons.send_rounded,
        'مرسلة مني',
        _createdByMe.length,
        AppColors.goldLight,
      ),
      if (_canManageAllGeneralTasks)
        (
          Icons.schedule_rounded,
          'متأخرة',
          _overdueCount,
          AppColors.classicError(true),
        ),
    ];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                borderRadius: AppRadius.all(AppRadius.lg),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < summary.length; i++) ...[
                    if (i > 0)
                      Container(
                        width: 1,
                        height: 38,
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(summary[i].$1, size: 17, color: summary[i].$4),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${summary[i].$3}',
                              maxLines: 1,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Text(
                            summary[i].$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.66),
                              fontSize: AppType.micro,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            height: 2,
            margin: const EdgeInsets.symmetric(horizontal: 24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.gold.withValues(alpha: 0),
                  AppColors.gold,
                  AppColors.gold.withValues(alpha: 0),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
        ],
      ),
    ).animate().fadeIn(duration: 320.ms).slideY(begin: -0.03);
  }

  // بلاطات تبويب متساوية بعدّادات حقيقية هي الفلتر + بحث حبة + شيبس حالة
  Widget _buildTabsSearchChips() {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    final tabs = <(String, String, IconData, int)>[
      (
        'mine',
        'المطلوبة مني',
        Icons.assignment_ind_rounded,
        _assignedToMe.length,
      ),
      ('created', 'المرسلة مني', Icons.send_rounded, _createdByMe.length),
      (
        'completed',
        'المكتملة',
        Icons.check_circle_rounded,
        _completedUnion.length,
      ),
      ('mentions', 'إشاراتي', Icons.alternate_email_rounded, _mentions.length),
      if (_canManageAllGeneralTasks)
        ('all', 'كل التكليفات', Icons.dashboard_rounded, _allTasks.length),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        children: [
          if (_loadError != null && _allTasks.isNotEmpty) ...[
            _errorBanner(),
            const SizedBox(height: 12),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < tabs.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _tabTile(tabs[i], scale)),
              ],
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _searchText = v),
            textInputAction: TextInputAction.search,
            style: TextStyle(
              fontSize: AppType.body,
              color: AppColors.classicText(_isDark),
            ),
            decoration: InputDecoration(
              hintText: 'بحث...',
              hintStyle: TextStyle(
                fontSize: AppType.body,
                color: AppColors.classicHint(_isDark),
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 20,
                color: AppColors.classicGold(_isDark),
              ),
              suffixIcon: _searchText.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح البحث',
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.classicText2(_isDark),
                      ),
                      onPressed: () => setState(() {
                        _searchText = '';
                        _searchCtrl.clear();
                      }),
                    ),
              filled: true,
              fillColor: AppColors.classicCard(_isDark),
              border: OutlineInputBorder(
                borderRadius: AppRadius.all(AppRadius.pill),
                borderSide: BorderSide(color: AppColors.classicBorder(_isDark)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppRadius.all(AppRadius.pill),
                borderSide: BorderSide(color: AppColors.classicBorder(_isDark)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppRadius.all(AppRadius.pill),
                borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 13,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _statusChip('open', 'المفتوحة', scale)),
              const SizedBox(width: 8),
              Expanded(child: _statusChip('completed', 'المكتملة', scale)),
              const SizedBox(width: 8),
              Expanded(child: _statusChip('all', 'الكل', scale)),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(delay: 80.ms, duration: 320.ms);
  }

  Widget _tabTile((String, String, IconData, int) tab, double scale) {
    final selected = _activeTab == tab.$1;
    final fg = selected ? Colors.white : AppColors.classicText(_isDark);
    return Semantics(
      button: true,
      selected: selected,
      label: '${tab.$2}: ${tab.$4}',
      child: Material(
        color: selected ? AppColors.navy : AppColors.classicCard(_isDark),
        borderRadius: AppRadius.all(AppRadius.lg),
        child: InkWell(
          onTap: () {
            if (_activeTab == tab.$1) return;
            AppHaptics.selection();
            setState(() => _activeTab = tab.$1);
          },
          borderRadius: AppRadius.all(AppRadius.lg),
          child: Container(
            height: 102 * scale,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: AppRadius.all(AppRadius.lg),
              border: Border.all(
                color: selected
                    ? AppColors.gold.withValues(alpha: 0.55)
                    : AppColors.classicBorder(_isDark),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  tab.$3,
                  size: 20,
                  color: selected
                      ? AppColors.goldLight
                      : AppColors.classicGold(_isDark),
                ),
                const SizedBox(height: 5),
                Text(
                  tab.$2,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: AppType.caption,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                    height: 1.25,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.gold
                        : AppColors.classicInner(_isDark),
                    borderRadius: AppRadius.all(AppRadius.pill),
                  ),
                  child: Text(
                    '${tab.$4}',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: AppType.micro,
                      fontWeight: FontWeight.w900,
                      color: selected
                          ? AppColors.navy
                          : AppColors.classicText2(_isDark),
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

  Widget _statusChip(String key, String label, double scale) {
    final selected = _statusFilter == key;
    return Material(
      color: selected ? AppColors.navy : AppColors.classicCard(_isDark),
      borderRadius: AppRadius.all(AppRadius.pill),
      child: InkWell(
        onTap: () {
          if (_statusFilter == key) return;
          AppHaptics.selection();
          setState(() => _statusFilter = key);
        },
        borderRadius: AppRadius.all(AppRadius.pill),
        child: Container(
          constraints: BoxConstraints(minHeight: 42 * scale),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: AppRadius.all(AppRadius.pill),
            border: Border.all(
              color: selected
                  ? AppColors.gold.withValues(alpha: 0.55)
                  : AppColors.classicBorder(_isDark),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AppColors.goldLight,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppType.caption,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                    color: selected
                        ? Colors.white
                        : AppColors.classicText2(_isDark),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorBanner() {
    final error = AppColors.classicError(_isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: error.withValues(alpha: _isDark ? 0.18 : 0.08),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 19, color: error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _loadError ?? '',
              style: TextStyle(
                fontSize: AppType.caption,
                fontWeight: FontWeight.w700,
                color: AppColors.classicText(_isDark),
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              AppHaptics.tap();
              _loadTasks();
            },
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('إعادة المحاولة', maxLines: 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorState() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 110),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: AppColors.classicError(_isDark).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.error_outline_rounded,
              size: 42,
              color: AppColors.classicError(_isDark),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'حدث خطأ',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppType.title,
              fontWeight: FontWeight.w900,
              color: AppColors.classicText(_isDark),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${_loadError ?? ''}\nتحقق من اتصالك ثم حاول مرة أخرى.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppType.body,
              height: 1.5,
              color: AppColors.classicText2(_isDark),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _isDark
                  ? AppColors.classicDarkInner
                  : AppColors.navy,
              foregroundColor: Colors.white,
              side: _isDark
                  ? BorderSide(color: AppColors.gold.withValues(alpha: 0.45))
                  : null,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.all(AppRadius.md),
              ),
            ),
            onPressed: () {
              AppHaptics.tap();
              _loadTasks();
            },
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('إعادة المحاولة', maxLines: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 110),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.assignment_late_rounded,
              size: 40,
              color: AppColors.classicGold(_isDark),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'لا توجد تكليفات مطابقة',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppType.title,
              fontWeight: FontWeight.w900,
              color: AppColors.classicText(_isDark),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'التبويب الحالي: $_activeTabLabel • الحالة: $_statusFilterLabel'
            '${_searchText.trim().isEmpty ? '' : ' • البحث: «${_searchText.trim()}»'}'
            '\nإجمالي التكليفات المرجعة من الخادم: ${_allTasks.length}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppType.caption,
              height: 1.5,
              color: AppColors.classicText2(_isDark),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.classicGold(_isDark),
              side: BorderSide(color: AppColors.classicGold(_isDark)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.all(AppRadius.md),
              ),
            ),
            onPressed: _clearFilters,
            icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
            label: const Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('عرض كل التكليفات', maxLines: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskCard(dynamic task) {
    final color = _statusColor(task);
    final overdue = _isOverdue(task);
    final accent = overdue ? AppColors.classicError(_isDark) : color;
    final actions = _assigneeActions(
      task,
      completeLabel: 'إتمام',
      run: (fn) => fn(),
    );

    return Semantics(
      button: true,
      label:
          'تكليف: ${task['TaskDescription'] ?? 'مهمة عامة'} — ${_statusText(task['Status'])}',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: AppCard(
          padding: EdgeInsets.zero,
          color: AppColors.classicCard(_isDark),
          onTap: () => _showTaskDetail(task),
          // بلا IntrinsicHeight: شبكة المعلومات LayoutBuilder، وLayoutBuilder
          // لا يدعم الأبعاد الجوهرية فينهار تخطيط الكارت كليًا (بيانات
          // موجودة ولا كروت). الشريط Positioned بارتفاع الكارت نفسه.
          child: Stack(
            children: [
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: 5,
                child: Container(color: accent),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 5),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                StatusBadge(
                                  label: _statusText(task['Status']),
                                  color: color,
                                ),
                                StatusBadge(
                                  label:
                                      'أولوية ${_priorityText(task['Priority'])}',
                                  color: _priorityColor(task['Priority']),
                                  icon: Icons.flag_rounded,
                                ),
                                if (overdue)
                                  StatusBadge(
                                    label: 'متأخرة',
                                    color: AppColors.classicError(_isDark),
                                    icon: Icons.schedule_rounded,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${task['TaskDescription'] ?? 'مهمة عامة'}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: AppType.title,
                          height: 1.45,
                          color: AppColors.classicText(_isDark),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _infoGrid(task, linkedTappable: true),
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _equalActionRow(actions),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(Color c, String text, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: c.withValues(alpha: _isDark ? 0.18 : 0.10),
      borderRadius: AppRadius.all(AppRadius.sm),
      border: Border.all(color: c.withValues(alpha: 0.30)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: c),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppType.caption,
              fontWeight: FontWeight.w700,
              color: c,
            ),
          ),
        ),
      ],
    ),
  );

  InputDecoration _inputDeco(String label, IconData icon) => InputDecoration(
    labelText: label,
    labelStyle: TextStyle(
      fontSize: AppType.body,
      color: AppColors.classicText2(_isDark),
    ),
    floatingLabelStyle: TextStyle(
      fontSize: AppType.body,
      fontWeight: FontWeight.w700,
      color: AppColors.classicGold(_isDark),
    ),
    prefixIcon: Icon(icon, size: 19, color: AppColors.classicGold(_isDark)),
    filled: true,
    fillColor: AppColors.classicCard(_isDark),
    border: OutlineInputBorder(
      borderRadius: AppRadius.all(AppRadius.sm),
      borderSide: BorderSide(color: AppColors.classicBorder(_isDark)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: AppRadius.all(AppRadius.sm),
      borderSide: BorderSide(color: AppColors.classicBorder(_isDark)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: AppRadius.all(AppRadius.sm),
      borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
    ),
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.md,
    ),
  );
}

class _PickOption<T> {
  final T? value;
  final String label;
  final String? subtitle;
  const _PickOption(this.value, this.label, [this.subtitle]);
}

class _PickResult<T> {
  final T? value;
  const _PickResult(this.value);
}

class _InfoCell {
  final IconData icon;
  final String label;
  final String value;
  final bool wide;
  const _InfoCell(this.icon, this.label, this.value, {this.wide = false});
}

class _TimelineStep {
  final String title;
  final String subtitle;
  final bool done;
  final bool current;
  final bool error;
  const _TimelineStep(
    this.title,
    this.subtitle, {
    this.done = false,
    this.current = false,
    this.error = false,
  });
}

// ═══════════════════════════════════════════════════════════
// خيط نقاش التكليف — مرآة مرحلة النقاش في بلازور: تعليقات وتحديثات
// تقدم للمشاركين فقط، مع مناداة (@) صريحة بمنتقي موظفين ببحث تُشعر
// المذكورين. القائمة والكاتب في نفس ملف شاشة التكليفات.
// ═══════════════════════════════════════════════════════════
class _TaskThread extends StatefulWidget {
  final int taskId;
  final List<dynamic> employees;
  final String currentUsername;

  const _TaskThread({
    super.key,
    required this.taskId,
    required this.employees,
    required this.currentUsername,
  });

  @override
  State<_TaskThread> createState() => _TaskThreadState();
}

class _TaskThreadState extends State<_TaskThread> {
  List<dynamic> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String _kind = 'Comment'; // Comment | Progress
  final _bodyCtrl = TextEditingController();
  final List<int> _mentionIds = [];
  final List<String> _mentionNames = [];

  bool get _isDark => ThemeService().isDarkMode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/tasks/${widget.taskId}/comments'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (mounted) {
          setState(() {
            if (data is List) _comments = data;
            _loading = false;
          });
        }
      } else {
        final data = jsonDecode(res.body);
        if (mounted) {
          setState(() {
            _error = data['message']?.toString();
            _loading = false;
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickMentions() async {
    AppHaptics.tap();
    final selected = Set<int>.from(_mentionIds);
    var query = '';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.classicCard(_isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, rawSetSheet) {
          // حماية من setState بعد إغلاق الورقة أثناء إجراء جارٍ
          void setSheet(void Function() fn) {
            if (sheetCtx.mounted) rawSetSheet(fn);
          }

          final media = MediaQuery.of(sheetCtx);
          final q = query.trim().toLowerCase();
          final visible = widget.employees.where((e) {
            final id = _gtAsInt(e['EmployeeID'] ?? e['EmployeeId']);
            if (id == null) return false;
            return q.isEmpty ||
                '${e['FullName'] ?? ''}'.toLowerCase().contains(q);
          }).toList();
          return Directionality(
            textDirection: ui.TextDirection.rtl,
            child: Padding(
              padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: media.size.height * 0.85,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.classicBorder(_isDark),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'مناداة زميل (@)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: AppType.title,
                                fontWeight: FontWeight.w900,
                                color: AppColors.classicText(_isDark),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'إغلاق',
                            onPressed: () => Navigator.pop(sheetCtx, false),
                            icon: Icon(
                              Icons.close_rounded,
                              color: AppColors.classicText2(_isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                      child: TextField(
                        onChanged: (v) => setSheet(() => query = v),
                        style: TextStyle(
                          fontSize: AppType.body,
                          color: AppColors.classicText(_isDark),
                        ),
                        decoration: InputDecoration(
                          hintText: 'بحث بالاسم...',
                          hintStyle: TextStyle(
                            fontSize: AppType.body,
                            color: AppColors.classicHint(_isDark),
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: AppColors.classicGold(_isDark),
                          ),
                          filled: true,
                          fillColor: AppColors.classicInner(_isDark),
                          border: OutlineInputBorder(
                            borderRadius: AppRadius.all(AppRadius.pill),
                            borderSide: BorderSide(
                              color: AppColors.classicBorder(_isDark),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: AppRadius.all(AppRadius.pill),
                            borderSide: BorderSide(
                              color: AppColors.classicBorder(_isDark),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: AppRadius.all(AppRadius.pill),
                            borderSide: const BorderSide(
                              color: AppColors.gold,
                              width: 1.4,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                    Flexible(
                      child: visible.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Text(
                                'لا توجد نتائج مطابقة',
                                style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: AppColors.classicText2(_isDark),
                                ),
                              ),
                            )
                          : ListView(
                              shrinkWrap: true,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              children: visible.map((e) {
                                final id = _gtAsInt(
                                  e['EmployeeID'] ?? e['EmployeeId'],
                                )!;
                                return CheckboxListTile(
                                  dense: true,
                                  value: selected.contains(id),
                                  activeColor: AppColors.gold,
                                  checkColor: AppColors.navy,
                                  title: Text(
                                    e['FullName'] ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: AppType.body,
                                      color: AppColors.classicText(_isDark),
                                    ),
                                  ),
                                  onChanged: (v) => setSheet(
                                    () => v == true
                                        ? selected.add(id)
                                        : selected.remove(id),
                                  ),
                                );
                              }).toList(),
                            ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: AppColors.classicBorder(_isDark),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.classicText(_isDark),
                                side: BorderSide(
                                  color: AppColors.classicBorder(_isDark),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: AppRadius.all(AppRadius.md),
                                ),
                              ),
                              onPressed: () => Navigator.pop(sheetCtx, false),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('إلغاء', maxLines: 1),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.gold,
                                foregroundColor: AppColors.navy,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: AppRadius.all(AppRadius.md),
                                ),
                              ),
                              onPressed: () => Navigator.pop(sheetCtx, true),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'تم',
                                  maxLines: 1,
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (ok != true) return;
    setState(() {
      _mentionIds
        ..clear()
        ..addAll(selected);
      _mentionNames
        ..clear()
        ..addAll(
          widget.employees
              .where(
                (e) => selected.contains(e['EmployeeID'] ?? e['EmployeeId']),
              )
              .map((e) => '${e['FullName'] ?? ''}'),
        );
    });
  }

  Future<void> _send() async {
    if (_bodyCtrl.text.trim().isEmpty || _sending) return;
    AppHaptics.tap();
    setState(() => _sending = true);
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/tasks/${widget.taskId}/comments'),
        headers: {
          ...SessionService.instance.authHeaders,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'body': _bodyCtrl.text.trim(),
          'kind': _kind,
          'mentionEmployeeIds': _mentionIds,
        }),
      );
      final data = jsonDecode(res.body);
      if (data['success'] == true) {
        _bodyCtrl.clear();
        setState(() {
          _mentionIds.clear();
          _mentionNames.clear();
        });
        await _load();
      } else if (mounted) {
        AppSnackbar.show(
          context,
          data['message'] ?? 'فشل إرسال التعليق',
          type: AppSnackType.error,
        );
      }
    } catch (_) {}
    if (mounted) setState(() => _sending = false);
  }

  // تاريخ عربي سطر واحد + وقت (نفس أسماء الشاشة)
  String _fmtDateTime(dynamic v) {
    if (v == null) return '';
    final dt = DateTime.tryParse(v.toString());
    if (dt == null) return '$v';
    final d = dt.toLocal();
    final period = d.hour >= 12 ? 'م' : 'ص';
    final hour12 = d.hour > 12 ? d.hour - 12 : (d.hour == 0 ? 12 : d.hour);
    return '${_GeneralTasksScreenState._weekdays[d.weekday - 1]}، ${d.day} '
        '${_GeneralTasksScreenState._months[d.month - 1]} ${d.year} • '
        '$hour12:${d.minute.toString().padLeft(2, '0')} $period';
  }

  Widget _kindChip(String kind, String label) {
    final selected = _kind == kind;
    return Material(
      color: selected ? AppColors.navy : AppColors.classicInner(_isDark),
      borderRadius: AppRadius.all(AppRadius.pill),
      child: InkWell(
        onTap: () {
          AppHaptics.selection();
          setState(() => _kind = kind);
        },
        borderRadius: AppRadius.all(AppRadius.pill),
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: AppRadius.all(AppRadius.pill),
            border: Border.all(
              color: selected
                  ? AppColors.gold.withValues(alpha: 0.55)
                  : AppColors.classicBorder(_isDark),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppType.caption,
              fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
              color: selected ? Colors.white : AppColors.classicText2(_isDark),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(
              Icons.forum_rounded,
              size: 17,
              color: AppColors.classicGold(_isDark),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'النقاش والتقدم',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: AppType.body,
                  color: AppColors.classicText(_isDark),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.gold,
              ),
            ),
          )
        else if (_error != null)
          Text(
            _error!,
            style: TextStyle(
              fontSize: AppType.caption,
              color: AppColors.classicError(_isDark),
            ),
          )
        else if (_comments.isEmpty)
          Text(
            'لا توجد تعليقات بعد — كن أول من يضيف تحديثًا.',
            style: TextStyle(
              fontSize: AppType.caption,
              color: AppColors.classicText2(_isDark),
            ),
          )
        else
          ..._comments.map((c) {
            final isProgress = c['Kind'] == 'Progress';
            final mentions = (c['MentionedNames'] as List?) ?? const [];
            final accent = isProgress
                ? AppColors.classicInfo(_isDark)
                : AppColors.classicGold(_isDark);
            return Container(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: _isDark ? 0.14 : 0.06),
                borderRadius: AppRadius.all(AppRadius.sm),
                border: Border.all(color: accent.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        isProgress
                            ? Icons.trending_up_rounded
                            : Icons.chat_bubble_outline_rounded,
                        size: 14,
                        color: accent,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '${c['AuthorName'] ?? c['AuthorUserName'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppType.caption,
                            fontWeight: FontWeight.w800,
                            color: AppColors.classicText(_isDark),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isProgress ? 'تحديث تقدم' : 'تعليق',
                        style: TextStyle(
                          fontSize: AppType.micro,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _fmtDateTime(c['CreatedAt']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppType.micro,
                      color: AppColors.classicHint(_isDark),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${c['Body'] ?? ''}',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      height: 1.55,
                      color: AppColors.classicText(_isDark),
                    ),
                  ),
                  if (mentions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(
                            alpha: _isDark ? 0.20 : 0.15,
                          ),
                          borderRadius: AppRadius.all(AppRadius.xs),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.campaign_rounded,
                              size: 13,
                              color: AppColors.classicGold(_isDark),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                mentions.join('، '),
                                style: TextStyle(
                                  fontSize: AppType.micro,
                                  color: AppColors.classicText(_isDark),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          }),
        const SizedBox(height: 8),
        Row(
          children: [
            _kindChip('Comment', 'تعليق'),
            const SizedBox(width: 6),
            _kindChip('Progress', 'تحديث تقدم'),
            const Spacer(),
            IconButton(
              onPressed: _pickMentions,
              icon: Icon(
                Icons.alternate_email_rounded,
                size: 19,
                color: _mentionIds.isEmpty
                    ? AppColors.classicText2(_isDark)
                    : AppColors.classicGold(_isDark),
              ),
              tooltip: 'مناداة',
            ),
          ],
        ),
        if (_mentionNames.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'المذكورون: ${_mentionNames.join('، ')}',
              style: TextStyle(
                fontSize: AppType.micro,
                fontWeight: FontWeight.w700,
                color: AppColors.classicGold(_isDark),
              ),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _bodyCtrl,
                maxLines: 3,
                maxLength: 2000,
                style: TextStyle(
                  fontSize: AppType.caption,
                  color: AppColors.classicText(_isDark),
                ),
                decoration: InputDecoration(
                  hintText: 'اكتب تعليقًا أو تحديث تقدم...',
                  hintStyle: TextStyle(
                    fontSize: AppType.caption,
                    color: AppColors.classicHint(_isDark),
                  ),
                  filled: true,
                  fillColor: AppColors.classicInner(_isDark),
                  border: OutlineInputBorder(
                    borderRadius: AppRadius.all(AppRadius.sm),
                    borderSide: BorderSide(
                      color: AppColors.classicBorder(_isDark),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: AppRadius.all(AppRadius.sm),
                    borderSide: BorderSide(
                      color: AppColors.classicBorder(_isDark),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: AppRadius.all(AppRadius.sm),
                    borderSide: const BorderSide(
                      color: AppColors.gold,
                      width: 1.4,
                    ),
                  ),
                  contentPadding: const EdgeInsets.all(10),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: AppColors.gold,
              shape: const CircleBorder(),
              child: IconButton(
                onPressed: _sending ? null : _send,
                tooltip: 'إرسال',
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.navy,
                        ),
                      )
                    : const Icon(Icons.send_rounded, color: AppColors.navy),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
