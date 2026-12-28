import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants.dart';
import '../core/auth/session_service.dart';

/// «ملفي» — الملف الشخصي للموظف المرتبط بالحساب نفسه فقط.
///
/// العقد مع الخادم: `GET /api/employees/me/profile` والرد
/// `{success: true, data: {employee, summary, attendance, requests,
/// tasks, salaries, advances, penalties}}`. الهوية من التوكن على
/// الخادم وحده؛ الفرونت لا يرسل أي معرّف موظف ولا يعرض بيانات غيره.
///
/// حدود صارمة (قائمة بيومى المعتمدة من أحمد):
/// - الرقم القومي مقنّع دائمًا: حتى لو وصل كاملًا بالخطأ يُقنَّع هنا
///   دفاعيًا ولا يُعرض منه أكثر من آخر أربعة أرقام.
/// - الرواتب المعتمدة أو المدفوعة فقط: أي صف راتب حالته معروفة
///   وغير ذلك يُحذف هنا أيضًا، فوق ضمان الخادم.
/// - لا تعديل لبيانات حساسة: الخدمة قراءة فقط، بلا أي نداء كتابة.
/// - لا كاش أوفلاين: الرد يحمل راتبًا ورقمًا قوميًا مقنّعًا، فلا يمر
///   على ApiClient الذي يخزّن الردود؛ نداء مباشر بترويسات الجلسة.
///
/// القراءة متسامحة: الحقول الاختيارية الغائبة تبقى فارغة وتخفيها
/// الشاشة، والأرقام قد تصل نصوصًا، والمفاتيح قد تصل PascalCase.
class MyProfileEmployee {
  final int? employeeId;
  final String? employeeCode;
  final String? fullName;
  final String? jobTitle;
  final String? department;
  final String? branchName;
  final String? managerName;
  final DateTime? hireDate;
  final String? employmentStatus;
  final String? phone;
  final String? email;

  /// الرقم القومي بعد التقنيع الدفاعي — لا يحمل القيمة الكاملة أبدًا.
  final String? nationalIdMasked;
  final String? photoUrl;
  final String? shiftName;

  const MyProfileEmployee({
    this.employeeId,
    this.employeeCode,
    this.fullName,
    this.jobTitle,
    this.department,
    this.branchName,
    this.managerName,
    this.hireDate,
    this.employmentStatus,
    this.phone,
    this.email,
    this.nationalIdMasked,
    this.photoUrl,
    this.shiftName,
  });

  factory MyProfileEmployee.fromJson(Map<String, dynamic> json) {
    return MyProfileEmployee(
      employeeId: profileAsInt(
        profilePick(json, const ['employeeId', 'id', 'employeeID']),
      ),
      employeeCode: profileAsText(
        profilePick(json, const ['employeeCode', 'code', 'empCode']),
      ),
      fullName: profileAsText(
        profilePick(json, const ['fullName', 'name', 'employeeName']),
      ),
      jobTitle: profileAsText(
        profilePick(json, const ['jobTitle', 'job', 'position', 'title']),
      ),
      department: profileAsText(
        profilePick(json, const ['department', 'departmentName', 'dept']),
      ),
      branchName: profileAsText(
        profilePick(json, const ['branchName', 'branch']),
      ),
      managerName: profileAsText(
        profilePick(json, const ['managerName', 'manager', 'directManager']),
      ),
      hireDate: profileAsDate(
        profilePick(json, const ['hireDate', 'hiringDate', 'joinDate']),
      ),
      employmentStatus: profileAsText(
        profilePick(
          json,
          const ['employmentStatus', 'status', 'employeeStatus'],
        ),
      ),
      phone: profileAsText(
        profilePick(json, const ['phone', 'mobile', 'phoneNumber']),
      ),
      email: profileAsText(profilePick(json, const ['email', 'mail'])),
      // يُقرأ المقنّع أولًا؛ وإن لم يصل إلا الكامل (خطأ خادم) يُقنَّع
      // هنا ولا يُحفظ كاملًا في أي مكان بالواجهة.
      nationalIdMasked: maskNationalId(
        profileAsText(
          profilePick(
            json,
            const [
              'nationalIdMasked',
              'nationalIDMasked',
              'maskedNationalId',
              'nationalId',
              'nationalID',
            ],
          ),
        ),
      ),
      photoUrl: profileAsText(
        profilePick(json, const ['photoUrl', 'photo', 'imageUrl', 'avatar']),
      ),
      shiftName: profileAsText(
        profilePick(json, const ['shiftName', 'shift']),
      ),
    );
  }
}

class MyProfileSummary {
  final int? attendanceDays;
  final int? absentDays;
  final int? lateMinutes;
  final int? pendingRequests;
  final int? openTasks;
  final double? latestNetSalary;
  final double? activeAdvancesTotal;
  final int? penaltiesCount;

  const MyProfileSummary({
    this.attendanceDays,
    this.absentDays,
    this.lateMinutes,
    this.pendingRequests,
    this.openTasks,
    this.latestNetSalary,
    this.activeAdvancesTotal,
    this.penaltiesCount,
  });

  factory MyProfileSummary.fromJson(Map<String, dynamic> json) {
    return MyProfileSummary(
      attendanceDays: profileAsInt(
        profilePick(
          json,
          const ['attendanceDays', 'presentDays', 'presentCount'],
        ),
      ),
      absentDays: profileAsInt(
        profilePick(json, const ['absentDays', 'absenceDays', 'absentCount']),
      ),
      lateMinutes: profileAsInt(
        profilePick(json, const ['lateMinutes', 'totalLateMinutes']),
      ),
      pendingRequests: profileAsInt(
        profilePick(
          json,
          const ['pendingRequests', 'pendingRequestsCount'],
        ),
      ),
      openTasks: profileAsInt(
        profilePick(json, const ['openTasks', 'openTasksCount']),
      ),
      latestNetSalary: profileAsDouble(
        profilePick(json, const ['latestNetSalary', 'lastNetSalary']),
      ),
      activeAdvancesTotal: profileAsDouble(
        profilePick(
          json,
          const ['activeAdvancesTotal', 'advancesTotal', 'loansTotal'],
        ),
      ),
      penaltiesCount: profileAsInt(
        profilePick(json, const ['penaltiesCount', 'penaltyCount']),
      ),
    );
  }
}

class MyProfileData {
  final MyProfileEmployee employee;
  final MyProfileSummary summary;
  final List<Map<String, dynamic>> attendance;
  final List<Map<String, dynamic>> requests;
  final List<Map<String, dynamic>> tasks;

  /// رواتب معتمدة أو مدفوعة فقط — مفلترة دفاعيًا عند القراءة.
  final List<Map<String, dynamic>> salaries;
  final List<Map<String, dynamic>> advances;
  final List<Map<String, dynamic>> penalties;

  const MyProfileData({
    required this.employee,
    required this.summary,
    this.attendance = const [],
    this.requests = const [],
    this.tasks = const [],
    this.salaries = const [],
    this.advances = const [],
    this.penalties = const [],
  });

  /// يقرأ جسم الرد كاملًا: مغلف `{success, data}` أو البيانات مباشرة.
  factory MyProfileData.fromResponse(dynamic decoded) {
    final root = profileAsMap(decoded);
    final inner = profileAsMap(profilePick(root, const ['data']));
    final data = inner.isNotEmpty ? inner : root;
    return MyProfileData(
      employee: MyProfileEmployee.fromJson(
        profileAsMap(profilePick(data, const ['employee', 'profile'])),
      ),
      summary: MyProfileSummary.fromJson(
        profileAsMap(profilePick(data, const ['summary', 'statistics'])),
      ),
      attendance: profileAsRows(
        profilePick(data, const ['attendance', 'attendanceRows']),
      ),
      requests: profileAsRows(
        profilePick(data, const ['requests', 'myRequests', 'exemptions']),
      ),
      tasks: profileAsRows(profilePick(data, const ['tasks', 'myTasks'])),
      salaries: profileAsRows(
        profilePick(data, const ['salaries', 'payrolls', 'payslips']),
      ).where(isApprovedOrPaidSalary).toList(),
      advances: profileAsRows(
        profilePick(data, const ['advances', 'loans', 'myAdvances']),
      ),
      penalties: profileAsRows(
        profilePick(data, const ['penalties', 'myPenalties']),
      ),
    );
  }
}

class MyProfileException implements Exception {
  final String message;
  const MyProfileException(this.message);

  @override
  String toString() => message;
}

class MyProfileService {
  static const Duration _timeout = Duration(seconds: 20);

  /// جلب ملف الموظف نفسه من التوكن — بلا أي معرّف في المسار أو الجسم.
  Future<MyProfileData> fetchMyProfile() async {
    final http.Response response;
    try {
      response = await http
          .get(
            Uri.parse('$baseUrl/api/employees/me/profile'),
            headers: SessionService.instance.authHeaders,
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const MyProfileException(
        'انتهت مهلة الاتصال بالخادم. تحقق من الشبكة وحاول مرة أخرى.',
      );
    } catch (_) {
      throw const MyProfileException(
        'تعذر الاتصال بالخادم. تحقق من الشبكة وحاول مرة أخرى.',
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final serverMessage = decoded is Map
          ? profileAsText(decoded['message'] ?? decoded['error'])
          : null;
      throw MyProfileException(
        serverMessage ??
            (response.statusCode == 404
                ? 'حسابك غير مرتبط بملف موظف بعد. تواصل مع إدارة الموارد البشرية.'
                : 'تعذر تحميل ملفك الشخصي (${response.statusCode}). حاول مرة أخرى.'),
      );
    }
    if (decoded is! Map) {
      throw const MyProfileException(
        'وصل رد غير متوقع من الخادم. حاول مرة أخرى.',
      );
    }
    final root = Map<String, dynamic>.from(decoded);
    if (profilePick(root, const ['success']) == false) {
      throw MyProfileException(
        profileAsText(profilePick(root, const ['message', 'error'])) ??
            'تعذر تحميل ملفك الشخصي. حاول مرة أخرى.',
      );
    }
    return MyProfileData.fromResponse(root);
  }
}

// ─────────────────────────────────────────────────────────────────
// قراءة متسامحة مشتركة بين الخدمة والشاشة
// ─────────────────────────────────────────────────────────────────

String _normKey(String key) =>
    key.toLowerCase().replaceAll(RegExp(r'[_\s-]'), '');

/// يلتقط أول قيمة غير فارغة من أسماء بديلة، بلا حساسية لحالة الأحرف
/// أو الشرطات السفلية (camelCase وPascalCase وsnake_case سواء).
dynamic profilePick(Map<String, dynamic> json, List<String> keys) {
  final byNorm = <String, dynamic>{};
  json.forEach((key, value) {
    byNorm.putIfAbsent(_normKey(key), () => value);
  });
  for (final key in keys) {
    final value = byNorm[_normKey(key)];
    if (value != null && value.toString().trim().isNotEmpty) return value;
  }
  return null;
}

Map<String, dynamic> profileAsMap(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return <String, dynamic>{};
}

/// قائمة صفوف من قائمة مباشرة أو مغلف `{items|rows|data}`.
List<Map<String, dynamic>> profileAsRows(dynamic value) {
  dynamic list = value;
  if (value is Map) {
    list = profilePick(
      Map<String, dynamic>.from(value),
      const ['items', 'rows', 'data', 'list'],
    );
  }
  if (list is! List) return const [];
  return list
      .whereType<Map>()
      .map((row) => Map<String, dynamic>.from(row))
      .toList();
}

String? profileAsText(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  if (text.isEmpty || text == 'null') return null;
  return text;
}

int? profileAsInt(dynamic value) {
  if (value is num) return value.toInt();
  final text = profileAsText(value)?.replaceAll(',', '');
  if (text == null) return null;
  return int.tryParse(text) ?? double.tryParse(text)?.toInt();
}

double? profileAsDouble(dynamic value) {
  if (value is num) return value.toDouble();
  final text = profileAsText(value)?.replaceAll(',', '');
  if (text == null) return null;
  return double.tryParse(text);
}

bool? profileAsBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = profileAsText(value)?.toLowerCase();
  if (text == null) return null;
  if (text == 'true' || text == '1' || text == 'نعم') return true;
  if (text == 'false' || text == '0' || text == 'لا') return false;
  return null;
}

/// تاريخ متسامح: ISO كامل أو `yyyy-MM-dd` أو `dd/MM/yyyy`.
DateTime? profileAsDate(dynamic value) {
  final text = profileAsText(value);
  if (text == null) return null;
  final iso = DateTime.tryParse(text.replaceFirst(' ', 'T'));
  if (iso != null) return iso;
  final parts = text.split(RegExp(r'[/\-]'));
  if (parts.length == 3) {
    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    final c = int.tryParse(parts[2].split(' ').first);
    if (a != null && b != null && c != null) {
      // أول جزء من أربع خانات = سنة أولًا، وإلا يوم/شهر/سنة.
      if (parts[0].length == 4) return DateTime(a, b, c);
      if (parts[2].trim().length >= 4) return DateTime(c, b, a);
    }
  }
  return null;
}

/// تقنيع الرقم القومي دفاعيًا: لا يُعرض أكثر من آخر أربعة أرقام مهما
/// وصل من الخادم، وكل رقم أو نجمة قبلها يتحول إلى نقطة تقنيع.
String? maskNationalId(String? raw) {
  final text = profileAsText(raw);
  if (text == null) return null;
  final digits = text.replaceAll(RegExp(r'[^0-9٠-٩]'), '');
  if (digits.isEmpty) return '••••••••';
  // وصل مقنّعًا أصلًا: لا نكشف إلا أرقامًا في آخر النص (حتى أربعة)؛
  // أرقام في أوله قبل النجوم قد تكون بداية الرقم فتُخفى كلها.
  if (text.contains('*') || text.contains('•')) {
    final trailing = RegExp(r'[0-9٠-٩]+$').firstMatch(text)?.group(0) ?? '';
    final visible = trailing.length <= 4
        ? trailing
        : trailing.substring(trailing.length - 4);
    final hiddenCount = text.length - visible.length;
    return '${'•' * (hiddenCount < 8 ? 8 : hiddenCount)}$visible';
  }
  final visible = digits.length <= 4
      ? digits
      : digits.substring(digits.length - 4);
  final hiddenCount = digits.length <= 4 ? 8 : digits.length - 4;
  return '${'•' * hiddenCount}$visible';
}

/// هل صف الراتب معتمد أو مدفوع؟ حالة معروفة غير ذلك تُحذف؛ وغياب
/// الحالة أصلًا يبقى على ضمان الخادم (يرسل المعتمد والمدفوع فقط).
bool isApprovedOrPaidSalary(Map<String, dynamic> row) {
  final status = profileAsText(
    profilePick(
      row,
      const ['status', 'paymentStatus', 'payrollStatus', 'state'],
    ),
  );
  if (status == null) return true;
  final s = status.trim().toLowerCase();
  if (s.contains('غير مدفوع') || s.contains('unpaid')) return false;
  if (s.contains('مدفوع') || s == 'paid') return true;
  if (s.contains('معتمد') || s == 'approved') return true;
  return false;
}
