import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/network/api_client.dart';

/// مهامي الموحدة — مهام النظام والتكليفات العامة في قائمة واحدة.
///
/// العقد مع الخادم:
/// `GET /api/my-tasks?tab=all|system|general|team|branch`
/// ومعاملات اختيارية `branchId` و`search`، والرد
/// `{success:true, data:{items, counts, branches, scope}}`،
/// و`counts` فيها عدّادات كل التبويبات في كل رد.
///
/// مرجع الفتح في كل عنصر (`refType`/`route`): التكليف العام
/// `generalTask`/`general-task-details`، ومهمة النظام بحسب
/// مستندها المرتبط: `opportunity`/`opportunity-details` ثم
/// `lead`/`lead-details` ثم `client`/`client-card`، وبلا مستند
/// `task`/`task-details`. والعنصر يحمل كمان `dueTime` وربط
/// المستند كما هو مخزن (`linkedEntityType`/`linkedEntityId`/
/// `linkedEntityTitle`) و`clientName`.
///
/// القراءة دفاعية بالكامل: أي حقل غائب أو بصيغة مختلفة (رقم كنص،
/// قائمة كنص مفصول، مفاتيح PascalCase) لا ينهار ولا يُخترع له بديل —
/// يبقى فارغًا وتخفيه الشاشة. العزل والصلاحيات من الخادم؛ الفرونت
/// يعرض ما رجع فقط.
class MyTaskAssignee {
  final int? id;
  final String? name;
  final int? branchId;
  final String? branchName;

  const MyTaskAssignee({this.id, this.name, this.branchId, this.branchName});

  factory MyTaskAssignee.fromJson(Map<String, dynamic> json) {
    return MyTaskAssignee(
      id: _asInt(_pick(json, const ['id', 'Id', 'ID', 'employeeId'])),
      name: _asText(
        _pick(json, const ['name', 'Name', 'fullName', 'FullName']),
      ),
      branchId: _asInt(_pick(json, const ['branchId', 'BranchId'])),
      branchName: _asText(_pick(json, const ['branchName', 'BranchName'])),
    );
  }
}

class MyTaskItem {
  final int? id;

  /// `system` أو `general` كما يرسلها الخادم؛ أي قيمة أخرى تبقى كما
  /// هي ولا تُعامل كأحد المصدرين.
  final String? source;
  final String? sourceType;
  final String? itemKey;
  final List<String> relation;
  final bool roleMine;
  final String? title;
  final String? description;
  final String? status;
  final String? priority;
  final DateTime? dueDate;

  /// وقت الاستحقاق كما أرسله الخادم (`HH:mm:ss` غالبًا)؛ يبقى
  /// نصًا لأن صيغته ليست تاريخًا كاملًا بالضرورة.
  final String? dueTime;
  final DateTime? createdAt;

  /// هل المهمة مفتوحة كما قال الخادم؛ `null` إن لم يقل.
  final bool? isOpen;
  final List<MyTaskAssignee> assignees;

  /// أسماء فروع المسؤولين كما أرسلها الخادم (قد تكون قائمة أو نصًا).
  final List<String> assigneeBranchNames;
  final int? documentBranchId;
  final String? documentBranchName;
  final String? refType;
  final int? refId;

  /// مسار الشاشة الأصلية كما أرسله الخادم: قيم العقد الحالي
  /// (`opportunity-details` وأخواتها)، وقد تصل صيغ بلازور
  /// القديمة من ردود أقدم فتبقى كما هي للراوتر الحالي.
  final String? route;

  /// ربط المستند كما هو مخزن على المهمة، واسم العميل/المحتمل
  /// المرتبط — للعرض على الكارت، واحتياطي للفتح إن غاب المرجع.
  final String? linkedEntityType;
  final int? linkedEntityId;
  final String? linkedEntityTitle;
  final String? clientName;

  const MyTaskItem({
    this.id,
    this.source,
    this.sourceType,
    this.itemKey,
    this.relation = const [],
    this.roleMine = false,
    this.title,
    this.description,
    this.status,
    this.priority,
    this.dueDate,
    this.dueTime,
    this.createdAt,
    this.isOpen,
    this.assignees = const [],
    this.assigneeBranchNames = const [],
    this.documentBranchId,
    this.documentBranchName,
    this.refType,
    this.refId,
    this.route,
    this.linkedEntityType,
    this.linkedEntityId,
    this.linkedEntityTitle,
    this.clientName,
  });

  bool get isGeneral => source?.trim().toLowerCase() == 'general';
  bool get isSystem => source?.trim().toLowerCase() == 'system';

  /// حالات مغلقة معروفة — تُستخدم فقط عند غياب `isOpen` من الخادم.
  static const Set<String> _closedStatuses = {
    'completed',
    'complete',
    'done',
    'closed',
    'cancelled',
    'canceled',
    'مكتملة',
    'مكتمل',
    'منتهية',
    'ملغاة',
    'ملغي',
    'مغلقة',
  };

  bool get looksClosed {
    if (isOpen != null) return !isOpen!;
    final s = status?.trim().toLowerCase();
    return s != null && _closedStatuses.contains(s);
  }

  bool get isOverdue {
    final due = dueDate;
    if (due == null || looksClosed) return false;
    return due.isBefore(DateTime.now());
  }

  /// كل أسماء المسؤولين الراجعة، بلا تكرار وبنفس ترتيب الخادم.
  List<String> get assigneeNames {
    final seen = <String>{};
    return [
      for (final a in assignees)
        if (a.name != null && seen.add(a.name!)) a.name!,
    ];
  }

  /// فروع المسؤولين: قائمة الخادم أولًا، وإلا فروع المسؤولين أنفسهم.
  List<String> get assigneeBranches {
    final source = assigneeBranchNames.isNotEmpty
        ? assigneeBranchNames
        : [
            for (final a in assignees)
              if (a.branchName != null) a.branchName!,
          ];
    final seen = <String>{};
    return [
      for (final name in source)
        if (seen.add(name)) name,
    ];
  }

  factory MyTaskItem.fromJson(Map<String, dynamic> json) {
    final rawAssignees = _pick(json, const ['assignees', 'Assignees']);
    return MyTaskItem(
      id: _asInt(_pick(json, const ['id', 'Id', 'ID', 'taskId', 'TaskID'])),
      source: _asText(_pick(json, const ['source', 'Source'])),
      sourceType: _asText(_pick(json, const ['sourceType', 'SourceType'])),
      itemKey: _asText(_pick(json, const ['itemKey', 'ItemKey'])),
      relation: _asTextList(_pick(json, const ['relation', 'Relation'])),
      roleMine: _asBool(_pick(json, const ['roleMine', 'RoleMine'])) ?? false,
      title: _asText(_pick(json, const ['title', 'Title'])),
      description: _asText(_pick(json, const ['description', 'Description'])),
      status: _asText(_pick(json, const ['status', 'Status'])),
      priority: _asText(_pick(json, const ['priority', 'Priority'])),
      dueDate: _asDate(_pick(json, const ['dueDate', 'DueDate'])),
      dueTime: _asText(_pick(json, const ['dueTime', 'DueTime'])),
      createdAt: _asDate(_pick(json, const ['createdAt', 'CreatedAt'])),
      isOpen: _asBool(_pick(json, const ['isOpen', 'IsOpen'])),
      assignees: [
        if (rawAssignees is List)
          for (final entry in rawAssignees)
            if (entry is Map)
              MyTaskAssignee.fromJson(Map<String, dynamic>.from(entry))
            else if (_asText(entry) != null)
              MyTaskAssignee(name: _asText(entry)),
      ],
      assigneeBranchNames: _asTextList(
        _pick(json, const ['assigneeBranchNames', 'AssigneeBranchNames']),
      ),
      documentBranchId: _asInt(
        _pick(json, const ['documentBranchId', 'DocumentBranchId']),
      ),
      documentBranchName: _asText(
        _pick(json, const ['documentBranchName', 'DocumentBranchName']),
      ),
      refType: _asText(_pick(json, const ['refType', 'RefType'])),
      refId: _asInt(_pick(json, const ['refId', 'RefId'])),
      route: _asText(_pick(json, const ['route', 'Route'])),
      linkedEntityType: _asText(
        _pick(json, const ['linkedEntityType', 'LinkedEntityType']),
      ),
      linkedEntityId: _asInt(
        _pick(json, const ['linkedEntityId', 'LinkedEntityId']),
      ),
      linkedEntityTitle: _asText(
        _pick(json, const ['linkedEntityTitle', 'LinkedEntityTitle']),
      ),
      clientName: _asText(_pick(json, const ['clientName', 'ClientName'])),
    );
  }
}

class MyTaskBranch {
  final int? id;
  final String? name;

  const MyTaskBranch({this.id, this.name});

  factory MyTaskBranch.fromJson(Map<String, dynamic> json) {
    return MyTaskBranch(
      id: _asInt(_pick(json, const ['id', 'Id', 'ID', 'branchId'])),
      name: _asText(_pick(json, const ['name', 'Name', 'branchName'])),
    );
  }
}

class MyTasksScope {
  final bool canSeeAllBranches;
  final int? branchId;
  final String? role;

  /// إضافات النطاق من الخادم: الفروع المسموحة، هل هو مدير فرع،
  /// رقمه كموظف، وهل يرى مهام النظام. تُقرأ كما هي؛ العزل نفسه
  /// من الخادم ولا تُبنى عليها واجهة مخترعة.
  final List<int> branchIds;
  final bool? isBranchManager;
  final int? employeeId;
  final bool? canSeeSystemTasks;
  final bool? canTeam;
  final bool? canBranch;

  const MyTasksScope({
    this.canSeeAllBranches = false,
    this.branchId,
    this.role,
    this.branchIds = const [],
    this.isBranchManager,
    this.employeeId,
    this.canSeeSystemTasks,
    this.canTeam,
    this.canBranch,
  });

  factory MyTasksScope.fromJson(Map<String, dynamic> json) {
    return MyTasksScope(
      canSeeAllBranches:
          _asBool(
            _pick(json, const ['canSeeAllBranches', 'CanSeeAllBranches']),
          ) ??
          false,
      branchId: _asInt(_pick(json, const ['branchId', 'BranchId'])),
      role: _asText(_pick(json, const ['role', 'Role'])),
      branchIds: _asIntList(_pick(json, const ['branchIds', 'BranchIds'])),
      isBranchManager: _asBool(
        _pick(json, const ['isBranchManager', 'IsBranchManager']),
      ),
      employeeId: _asInt(_pick(json, const ['employeeId', 'EmployeeId'])),
      canSeeSystemTasks: _asBool(
        _pick(json, const ['canSeeSystemTasks', 'CanSeeSystemTasks']),
      ),
      canTeam: _asBool(_pick(json, const ['canTeam', 'CanTeam'])),
      canBranch: _asBool(_pick(json, const ['canBranch', 'CanBranch'])),
    );
  }
}

class MyTasksResult {
  final List<MyTaskItem> items;

  /// عدّادات المهام المفتوحة لكل تبويب كما أرسلها الخادم؛ التبويب
  /// الغائب من الخريطة لا عدّاد له ولا يُخترع له صفر.
  final Map<String, int> counts;
  final List<MyTaskBranch> branches;
  final MyTasksScope scope;
  final bool? canTeam;
  final bool? canBranch;
  final List<String> sourcesUnavailable;

  const MyTasksResult({
    this.items = const [],
    this.counts = const {},
    this.branches = const [],
    this.scope = const MyTasksScope(),
    this.canTeam,
    this.canBranch,
    this.sourcesUnavailable = const [],
  });

  int? countOf(String tab) => counts[tab];
}

/// خطأ تحميل مهامي برسالة عربية واضحة للشاشة.
class MyTasksException implements Exception {
  final String message;
  const MyTasksException(this.message);

  @override
  String toString() => message;
}

class MyTasksService {
  const MyTasksService();

  Future<MyTasksResult> fetch({
    required String tab,
    int? branchId,
    String? search,
  }) async {
    final query = <String, dynamic>{
      'tab': tab,
      if (branchId != null) 'branchId': branchId,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };
    try {
      // تحديث إجباري: مهامي قائمة تشغيلية، ونسخة كاش قديمة قد تخفي
      // مهمة جديدة أو تُبقي منتهية. المهلة أطول من الافتراضية لأن
      // التجميع يمس مصدرين وفروعًا.
      final response = await ApiClient.instance.get(
        '/api/my-tasks',
        query: query,
        forceRefresh: true,
        timeout: const Duration(seconds: 45),
      );
      if (response.statusCode == 404) {
        throw const MyTasksException(
          'خدمة «مهامي» غير منشورة على الخادم بعد (رمز الحالة: 404). '
          'جرّب إعادة المحاولة بعد نشر الباك إند.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw MyTasksException(
          _serverMessage(response.body) ??
              'تعذر تحميل مهامي (رمز الحالة: ${response.statusCode})',
        );
      }
      final decoded = jsonDecode(response.body);
      return parse(decoded);
    } on MyTasksException {
      rethrow;
    } on TimeoutException {
      throw const MyTasksException(
        'انتهت مهلة تحميل مهامي، تحقق من الاتصال وجرّب إعادة المحاولة',
      );
    } on SocketException {
      throw const MyTasksException(
        'تعذر الاتصال بالخادم لتحميل مهامي، تحقق من الإنترنت',
      );
    } on FormatException {
      throw const MyTasksException(
        'تعذر تحميل مهامي: استجابة غير متوقعة من الخادم',
      );
    } catch (_) {
      throw const MyTasksException('تعذر تحميل مهامي، جرّب إعادة المحاولة');
    }
  }

  /// فك الرد المتسامح: المغلف `{success, data:{...}}` هو العقد، وأي
  /// غياب لحقل داخله يبقى فارغًا. `success:false` خطأ واضح لا قائمة
  /// فارغة صامتة.
  static MyTasksResult parse(dynamic decoded) {
    if (decoded is List) {
      // قائمة مباشرة بلا مغلف: عناصر فقط، بلا عدّادات ولا نطاق مخترع.
      return MyTasksResult(items: _parseItems(decoded));
    }
    if (decoded is! Map) {
      throw const MyTasksException(
        'تعذر تحميل مهامي: استجابة غير متوقعة من الخادم',
      );
    }
    final root = Map<String, dynamic>.from(decoded);
    final success = _asBool(_pick(root, const ['success', 'Success']));
    if (success == false) {
      throw MyTasksException(
        _asText(_pick(root, const ['message', 'Message', 'error'])) ??
            'تعذر تحميل مهامي من الخادم',
      );
    }
    final rawData = _pick(root, const ['data', 'Data']);
    final data = rawData is Map ? Map<String, dynamic>.from(rawData) : root;
    final rawCounts = _pick(data, const ['counts', 'Counts']);
    final rawBranches = _pick(data, const ['branches', 'Branches']);
    final rawScope = _pick(data, const ['scope', 'Scope']);
    return MyTasksResult(
      items: _parseItems(_pick(data, const ['items', 'Items'])),
      counts: {
        if (rawCounts is Map)
          for (final entry in rawCounts.entries)
            if (_asInt(entry.value) != null)
              entry.key.toString(): _asInt(entry.value)!,
      },
      branches: [
        if (rawBranches is List)
          for (final entry in rawBranches)
            if (entry is Map)
              MyTaskBranch.fromJson(Map<String, dynamic>.from(entry)),
      ],
      scope: rawScope is Map
          ? MyTasksScope.fromJson(Map<String, dynamic>.from(rawScope))
          : const MyTasksScope(),
      canTeam: _asBool(_pick(data, const ['canTeam', 'CanTeam'])),
      canBranch: _asBool(_pick(data, const ['canBranch', 'CanBranch'])),
      sourcesUnavailable: _asTextList(
        _pick(data, const ['sourcesUnavailable', 'SourcesUnavailable']),
      ),
    );
  }

  static List<MyTaskItem> _parseItems(dynamic raw) {
    if (raw is! List) return const [];
    return [
      for (final entry in raw)
        if (entry is Map) MyTaskItem.fromJson(Map<String, dynamic>.from(entry)),
    ];
  }

  static String? _serverMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        return _asText(
          _pick(Map<String, dynamic>.from(decoded), const [
            'message',
            'Message',
            'error',
            'Error',
          ]),
        );
      }
    } catch (_) {}
    return null;
  }
}

// ── قراءات متسامحة مشتركة ──

dynamic _pick(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    if (json.containsKey(key) && json[key] != null) return json[key];
  }
  return null;
}

int? _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String? _asText(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

bool? _asBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final text = value.trim().toLowerCase();
    if (text == 'true' || text == '1') return true;
    if (text == 'false' || text == '0') return false;
  }
  return null;
}

DateTime? _asDate(dynamic value) {
  final text = _asText(value);
  if (text == null) return null;
  return DateTime.tryParse(text)?.toLocal();
}

List<String> _asTextList(dynamic value) {
  if (value is List) {
    return [
      for (final entry in value)
        if (_asText(entry) != null) _asText(entry)!,
    ];
  }
  final text = _asText(value);
  if (text == null) return const [];
  return [
    for (final part in text.split(RegExp(r'[،,]')))
      if (part.trim().isNotEmpty) part.trim(),
  ];
}

List<int> _asIntList(dynamic value) {
  if (value is List) {
    return [
      for (final entry in value)
        if (_asInt(entry) != null) _asInt(entry)!,
    ];
  }
  final single = _asInt(value);
  return single == null ? const [] : [single];
}
