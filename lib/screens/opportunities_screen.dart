import 'package:flutter/material.dart';
import '../widgets/app_snackbar.dart';
import '../services/app_colors.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/app_haptics.dart';
import '../features/home/widgets/staggered_reveal.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:excel/excel.dart' as excel; // ✅ أضف as excel
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import '../constants.dart';
import '../services/icon_utils.dart';
import '../services/permission_service.dart';
import 'add_opportunity_screen.dart';
import 'opportunity_details_screen.dart';
import 'closure_approval_requests_screen.dart'
    show ClosureApprovalRequestsScreen;
import 'lost_recovery_screen.dart';
import 'general_tasks_screen.dart';
import '../core/auth/session_service.dart';


import '../widgets/app_drawer.dart';
import '../widgets/design_kit.dart';
import '../services/design_tokens.dart';
class OpportunitiesScreen extends StatefulWidget {
  final int userId;
  final String username;

  const OpportunitiesScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<OpportunitiesScreen> createState() => _OpportunitiesScreenState();
}

class _OpportunitiesScreenState extends State<OpportunitiesScreen> {
  List<dynamic> opportunities = [];
  List<dynamic> stages = [];
  List<dynamic> sources = [];
  List<dynamic> adTypes = [];
  List<dynamic> employees = [];

  Map<String, dynamic> summary = {};
  bool loading = true;
    // ✅ Pagination
  int currentPage = 1;
  int totalPages = 1;
  bool hasMore = true;
  bool loadingMore = false;
  final ScrollController _scrollController = ScrollController();
    // ✅ متغيرات الـ Summary Carousel
  int _currentSummaryPage = 0;
  final PageController _summaryPageController = PageController(viewportFraction: 0.93);
  String searchQuery = '';
  String _viewMode = 'cards'; // cards | grid | compact
  bool _loadError = false;

  int? selectedStageId;
  int? selectedSourceId;
  int? selectedAdTypeId;
  int? selectedEmployeeId;
  String? selectedFollowUpStatus;
  String? sortBy;
  
  // ✅ فلتر التاريخ
  DateTime? dateFrom;
  DateTime? dateTo;
  
  Timer? _debounceTimer;

  final TextEditingController _searchController = TextEditingController();

  int get _activeFiltersCount {
    int count = 0;
    if (selectedStageId != null) count++;
    if (selectedSourceId != null) count++;
    if (selectedAdTypeId != null) count++;
    if (selectedEmployeeId != null) count++;
    if (selectedFollowUpStatus != null) count++;
    if (searchQuery.isNotEmpty) count++;
    if (sortBy != null) count++;
    if (dateFrom != null) count++;
    if (dateTo != null) count++;
    return count;
  }

@override
void initState() {
  super.initState();
  _loadViewMode();
  _loadData();
  
  // ✅ Listener للـ Scroll
  _scrollController.addListener(() {
    if (_scrollController.position.pixels >= 
        _scrollController.position.maxScrollExtent - 200) {
      _loadMoreOpportunities();
    }
  });
}
// ===================================
// 🖨️ دوال التصدير والطباعة (تم التعديل لجلب الداتا من السيرفر)
// ===================================

/// ✅ دالة جديدة: تجلب كل البيانات من السيرفر حسب الفلاتر الحالية
Future<List<dynamic>> _fetchAllDataForReport() async {
  try {
    // نجهز الرابط بنفس الفلاتر المستخدمة في الشاشة
    String url = '$baseUrl/api/opportunities?limit=10000'; // رقم كبير لجلب الكل

    if (searchQuery.isNotEmpty) url += '&search=$searchQuery';
    if (selectedStageId != null) url += '&stageId=$selectedStageId';
    if (selectedSourceId != null) url += '&sourceId=$selectedSourceId';
    if (selectedAdTypeId != null) url += '&adTypeId=$selectedAdTypeId';
    if (selectedEmployeeId != null) url += '&employeeId=$selectedEmployeeId';
    if (selectedFollowUpStatus != null) url += '&followUpStatus=$selectedFollowUpStatus';
    if (sortBy != null) url += '&sortBy=$sortBy';
    if (dateFrom != null) url += '&dateFrom=${_formatDateForApi(dateFrom!)}';
    if (dateTo != null) url += '&dateTo=${_formatDateForApi(dateTo!)}';

    final res = await http.get(Uri.parse(url), headers: SessionService.instance.authHeaders);

    if (res.statusCode == 200) {
      final responseData = jsonDecode(res.body);
      // تأكد أن الاستجابة تحتوي على Data list
      return responseData['data'] ?? [];
    } else {
      debugPrint('Error fetching report data: ${res.statusCode}');
      return [];
    }
  } catch (e) {
    debugPrint('Exception in report fetch: $e');
    return [];
  }
}

Future<void> _exportToExcel() async {
  try {
    _showSnackBar('جاري تحضير ملف Excel...', Colors.blue);
    
    // 1️⃣ جلب البيانات من السيرفر
    final data = await _fetchAllDataForReport();
    
    if (data.isEmpty) {
      _showSnackBar('لا توجد بيانات للتصدير', Colors.orange);
      return;
    }

    var excelFile = excel.Excel.createExcel();
    excel.Sheet sheetObject = excelFile['الفرص'];

    // إضافة العناوين
    sheetObject.appendRow([
      excel.TextCellValue('العميل'),
      excel.TextCellValue('الهاتف'),
      excel.TextCellValue('المرحلة'),
      excel.TextCellValue('المصدر'),
      excel.TextCellValue('الحملة'),
      excel.TextCellValue('الموظف'),
      excel.TextCellValue('القيمة'),
      excel.TextCellValue('أول تواصل'),
      excel.TextCellValue('آخر تواصل'),
      excel.TextCellValue('عدد التواصلات'),
      excel.TextCellValue('حالة المتابعة'),
      excel.TextCellValue('المنتج المهتم به'),
    ]);

    for (var opp in data) {
      sheetObject.appendRow([
        excel.TextCellValue(opp['ClientName'] ?? ''),
        excel.TextCellValue(opp['Phone1'] ?? ''),
        excel.TextCellValue(opp['StageNameAr'] ?? opp['StageName'] ?? ''),
        excel.TextCellValue(opp['SourceNameAr'] ?? opp['SourceName'] ?? ''),
        excel.TextCellValue(opp['AdTypeName'] ?? ''),
        excel.TextCellValue(opp['EmployeeName'] ?? ''),
        excel.TextCellValue(_formatCurrency(opp['ExpectedValue'] ?? 0)),
        excel.TextCellValue(_formatDateShort(opp['FirstContactDate'])),
        excel.TextCellValue(_formatDateShort(opp['LastContactDate'])),
        excel.TextCellValue('${opp['InteractionCount'] ?? 0}'),
        excel.TextCellValue(_getFollowUpStatusText(opp['FollowUpStatus'])),
        excel.TextCellValue(opp['InterestedProduct'] ?? ''),
      ]);
    }

    var fileBytes = excelFile.save();
    if (fileBytes == null) return;

    final directory = await getApplicationDocumentsDirectory();
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final fileName = 'opportunities_report_$timestamp.xlsx';
    final file = File('${directory.path}/$fileName');
    
    await file.writeAsBytes(fileBytes);
    
    await Share.shareXFiles([XFile(file.path)], 
        text: 'تقرير الفرص - ${_getDateRangeForReport()}');
    
    _showSnackBar('تم تصدير الملف بنجاح', Colors.green);
  } catch (e) {
    _showSnackBar('حدث خطأ أثناء التصدير: $e', Colors.red);
  }
}

Future<void> _exportToPDF() async {
  try {
    _showSnackBar('جاري تحضير ملف PDF...', Colors.blue);

    final data = await _fetchAllDataForReport();

    if (data.isEmpty) {
      _showSnackBar('لا توجد بيانات للتصدير', Colors.orange);
      return;
    }

    final fontData = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
    final ttf = pw.Font.ttf(fontData);

    // 1️⃣ عكسنا ترتيب البيانات (المنتج في الأول -> العميل في الآخر)
    final List<List<String>> tableData = data.map((item) {
      return <String>[
        (item['InterestedProduct'] ?? '').toString(),      // 0. المنتج (يسار الصفحة)
        _getFollowUpStatusText(item['FollowUpStatus']),    // 1. المتابعة
        '${item['InteractionCount'] ?? 0}',                // 2. العدد
        _formatDateShort(item['LastContactDate']),         // 3. آخر تواصل
        _formatDateShort(item['FirstContactDate']),        // 4. أول تواصل
        _formatCurrency(item['ExpectedValue'] ?? 0),       // 5. القيمة
        (item['EmployeeName'] ?? '').toString(),           // 6. الموظف
        (item['AdTypeName'] ?? '').toString(),             // 7. الحملة
        (item['SourceNameAr'] ?? item['SourceName'] ?? '').toString(), // 8. المصدر
        (item['StageNameAr'] ?? item['StageName'] ?? '').toString(),   // 9. المرحلة
        (item['Phone1'] ?? '').toString(),                 // 10. الهاتف
        (item['ClientName'] ?? '').toString(),             // 11. العميل (يمين الصفحة)
      ];
    }).toList();

    // 2️⃣ عكسنا ترتيب العناوين ليطابق البيانات
    const headers = [
      'المنتج',
      'المتابعة',
      'العدد',
      'آخر تواصل',
      'أول تواصل',
      'القيمة',
      'الموظف',
      'الحملة',
      'المصدر',
      'المرحلة',
      'الهاتف',
      'العميل'
    ];

    final pdf = pw.Document();
    
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(10),
        theme: pw.ThemeData.withFont(base: ttf),
        textDirection: pw.TextDirection.rtl, // اتجاه الصفحة ككل

        header: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 10),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey, width: 0.5)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'تقرير فرص البيع',
                    style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, font: ttf),
                    textDirection: pw.TextDirection.rtl,
                  ),
                  pw.Text(
                    _getDateRangeForReport(),
                    style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700, font: ttf),
                    textDirection: pw.TextDirection.rtl,
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'COCOBOLO FURNITURE',
                    style: pw.TextStyle(fontSize: 10, color: PdfColors.amber700, font: ttf),
                    textDirection: pw.TextDirection.rtl,
                  ),
                  pw.Text(
                    DateFormat('yyyy/MM/dd - HH:mm').format(DateTime.now()),
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey),
                  ),
                ],
              ),
            ],
          ),
        ),

        build: (context) => [
          pw.Table.fromTextArray(
            context: context,
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            headers: headers,
            data: tableData,
            
            // ✅ عكسنا توزيع المساحات (رقم 0 هو المنتج، رقم 11 هو العميل)
            columnWidths: {
              0: const pw.FlexColumnWidth(2.0), // المنتج
              1: const pw.FlexColumnWidth(1.5), // المتابعة
              2: const pw.FlexColumnWidth(0.8), // العدد
              3: const pw.FlexColumnWidth(1.3), // آخر تواصل
              4: const pw.FlexColumnWidth(1.3), // أول تواصل
              5: const pw.FlexColumnWidth(1.4), // القيمة
              6: const pw.FlexColumnWidth(1.8), // الموظف
              7: const pw.FlexColumnWidth(1.5), // الحملة
              8: const pw.FlexColumnWidth(1.5), // المصدر
              9: const pw.FlexColumnWidth(1.5), // المرحلة
              10: const pw.FlexColumnWidth(1.8), // الهاتف
              11: const pw.FlexColumnWidth(2.5), // العميل (أعرض واحد)
            },

            headerStyle: pw.TextStyle(
              font: ttf, 
              fontSize: 9, 
              fontWeight: pw.FontWeight.bold, 
              color: PdfColors.white
            ),
            cellStyle: pw.TextStyle(font: ttf, fontSize: 7),
            headerAlignment: pw.Alignment.center,
            cellAlignment: pw.Alignment.center,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
          ),
        ],

        footer: (context) => pw.Container(
          alignment: pw.Alignment.center,
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(
            'صفحة ${context.pageNumber} من ${context.pagesCount}',
            style: pw.TextStyle(color: PdfColors.grey, fontSize: 8, font: ttf),
            textDirection: pw.TextDirection.rtl,
          ),
        ),
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => pdf.save(),
      name: 'opportunities_report.pdf',
    );
    
  } catch (e) {
    _showSnackBar('حدث خطأ: $e', Colors.red);
  }
}


Future<void> _printReport() async {
  try {
    _showSnackBar('جاري تحضير الطباعة...', Colors.blue);
    
    // 1️⃣ جلب البيانات من السيرفر
    final data = await _fetchAllDataForReport();
    
    if (data.isEmpty) {
      _showSnackBar('لا توجد بيانات للطباعة', Colors.orange);
      return;
    }

    final fontData = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
    final ttf = pw.Font.ttf(fontData);

    final pdf = pw.Document();
    
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        build: (context) => [
          pw.Center(
             child: pw.Text('تقرير الفرص', 
              style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, font: ttf), textDirection: pw.TextDirection.rtl),
          ),
          pw.SizedBox(height: 20),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300),
            children: [
               pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  _buildTableCell('العميل', ttf, isHeader: true),
                  _buildTableCell('الهاتف', ttf, isHeader: true),
                  _buildTableCell('المرحلة', ttf, isHeader: true),
                  _buildTableCell('آخر تواصل', ttf, isHeader: true),
                ],
              ),
              ...data.map((opp) => pw.TableRow(
                children: [
                   _buildTableCell(opp['ClientName'] ?? '', ttf),
                   _buildTableCell(opp['Phone1'] ?? '', ttf),
                   _buildTableCell(opp['StageNameAr'] ?? opp['StageName'] ?? '', ttf),
                   _buildTableCell(_formatDaysAgo(opp['LastContactDate']), ttf),
                ]
              )).toList(),
            ],
          ),
        ],
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => pdf.save(),
      name: 'opportunities_report.pdf',
    );
    
  } catch (e) {
    _showSnackBar('حدث خطأ أثناء الطباعة: $e', Colors.red);
  }
}

// ===================================
// 🔧 دوال مساعدة للـ PDF (توضع مرة واحدة فقط في نهاية الكلاس)
// ===================================

// ✅ دالة بناء الخلية (معدلة لتناسب الـ 12 عمود)
pw.Widget _buildTableCell(String text, pw.Font font, {bool isHeader = false}) {
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 4),
    alignment: pw.Alignment.center, // توسيط المحتوى
    child: pw.Text(
      text,
      style: pw.TextStyle(
        font: font,
        fontSize: isHeader ? 8 : 7, // خط صغير عشان يكفي الصفحة
        fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: isHeader ? PdfColors.black : PdfColors.grey800,
      ),
      textDirection: pw.TextDirection.rtl,
      textAlign: pw.TextAlign.center,
      maxLines: 2, // لو النص طويل ينزل سطر
    ),
  );
}

// ✅ دالة الإحصائيات (لو لسه بتستخدمها في مكان تاني)
pw.Widget _buildPdfStat(String label, String value, pw.Font font) {
  return pw.Column(
    children: [
      pw.Text(
        value, 
        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, font: font, fontSize: 12),
        textDirection: pw.TextDirection.rtl,
      ),
      pw.SizedBox(height: 2),
      pw.Text(
        label, 
        style: pw.TextStyle(color: PdfColors.grey, font: font, fontSize: 8),
        textDirection: pw.TextDirection.rtl,
      ),
    ],
  );
}
@override
void dispose() {
  _searchController.dispose();
  _debounceTimer?.cancel();
  _scrollController.dispose();
  super.dispose();
}

  Future<void> _loadData() async {
    setState(() => loading = true);
    await Future.wait([
      _fetchStages(),
      _fetchSources(),
      _fetchAdTypes(),
      _fetchEmployees(),
      _fetchSummary(),
      _fetchOpportunities(),
    ]);
    setState(() => loading = false);
  }

  Future<void> _fetchStages() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/opportunities/stages'), headers: SessionService.instance.authHeaders);
      if (res.statusCode == 200) {
        setState(() => stages = jsonDecode(res.body));
      }
    } catch (e) {
      debugPrint('Error fetching stages: $e');
    }
  }

  Future<void> _fetchSources() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/opportunities/sources'), headers: SessionService.instance.authHeaders);
      if (res.statusCode == 200) {
        setState(() => sources = jsonDecode(res.body));
      }
    } catch (e) {
      debugPrint('Error fetching sources: $e');
    }
  }

  Future<void> _fetchAdTypes() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/opportunities/ad-types'), headers: SessionService.instance.authHeaders);
      if (res.statusCode == 200) {
        setState(() => adTypes = jsonDecode(res.body));
      }
    } catch (e) {
      debugPrint('Error fetching ad types: $e');
    }
  }

  Future<void> _fetchEmployees() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/opportunities/employees'), headers: SessionService.instance.authHeaders);
      if (res.statusCode == 200) {
        setState(() => employees = jsonDecode(res.body));
      }
    } catch (e) {
      debugPrint('Error fetching employees: $e');
    }
  }

  Future<void> _fetchSummary() async {
  try {
    String url = '$baseUrl/api/opportunities/summary?username=${widget.username}';
    if (selectedEmployeeId != null) url += '&employeeId=$selectedEmployeeId';
    if (selectedSourceId != null) url += '&sourceId=$selectedSourceId';
    if (selectedAdTypeId != null) url += '&adTypeId=$selectedAdTypeId';
    if (selectedStageId != null) url += '&stageId=$selectedStageId';
    if (dateFrom != null) url += '&dateFrom=${_formatDateForApi(dateFrom!)}';
    if (dateTo != null) url += '&dateTo=${_formatDateForApi(dateTo!)}';

    debugPrint('📊 Summary URL: $url'); // ✅ للتأكد

    final res = await http.get(Uri.parse(url), headers: SessionService.instance.authHeaders);
    if (res.statusCode == 200) {
      setState(() => summary = jsonDecode(res.body));
    }
  } catch (e) {
    debugPrint('Error fetching summary: $e');
  }
}

Future<void> _loadViewMode() async {
  final prefs = await SharedPreferences.getInstance();
  final vm = prefs.getString('opportunities_view_mode');
  if (mounted && vm != null && ['cards', 'grid', 'compact'].contains(vm)) {
    setState(() => _viewMode = vm);
  }
}

Future<void> _setViewMode(String mode) async {
  AppHaptics.selection();
  setState(() => _viewMode = mode);
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('opportunities_view_mode', mode);
}

Future<void> _fetchOpportunities({bool reset = true}) async {
  try {
    if (reset) {
      currentPage = 1;
      hasMore = true;
    }

    String url = '$baseUrl/api/opportunities?page=$currentPage&limit=30';

    if (searchQuery.isNotEmpty) url += '&search=$searchQuery';
    if (selectedStageId != null) url += '&stageId=$selectedStageId';
    if (selectedSourceId != null) url += '&sourceId=$selectedSourceId';
    if (selectedAdTypeId != null) url += '&adTypeId=$selectedAdTypeId';
    if (selectedEmployeeId != null) url += '&employeeId=$selectedEmployeeId';
    if (selectedFollowUpStatus != null) url += '&followUpStatus=$selectedFollowUpStatus';
    if (sortBy != null) url += '&sortBy=$sortBy';
    if (dateFrom != null) url += '&dateFrom=${_formatDateForApi(dateFrom!)}';
    if (dateTo != null) url += '&dateTo=${_formatDateForApi(dateTo!)}';

    final res = await http.get(Uri.parse(url), headers: SessionService.instance.authHeaders);

    if (res.statusCode == 200) {
      final responseData = jsonDecode(res.body);

      setState(() {
        _loadError = false;
        if (reset) {
          opportunities = responseData['data'];
        } else {
          opportunities.addAll(responseData['data']);
        }
        
        currentPage = responseData['pagination']['page'];
        totalPages = responseData['pagination']['totalPages'];
        hasMore = responseData['pagination']['hasMore'];
      });
    } else if (reset && mounted) {
      setState(() => _loadError = true);
    }
  } catch (e) {
    print('❌ Error: $e');
    if (reset && mounted) setState(() => _loadError = true);
  }
}

List<Map<String, dynamic>> _prepareReportData() {
  // بنفس الفلاتر المستخدمة في الشاشة
  var filteredData = opportunities.where((opp) {
    // فلتر البحث في الاسم أو الهاتف
    if (searchQuery.isNotEmpty) {
      final name = (opp['ClientName'] ?? '').toString().toLowerCase();
      final phone = (opp['Phone1'] ?? '').toString().toLowerCase();
      if (!name.contains(searchQuery.toLowerCase()) && 
          !phone.contains(searchQuery.toLowerCase())) {
        return false;
      }
    }
    
    // فلتر المرحلة
    if (selectedStageId != null && opp['StageID'] != selectedStageId) {
      return false;
    }
    
    // فلتر المصدر
    if (selectedSourceId != null && opp['SourceID'] != selectedSourceId) {
      return false;
    }
    
    // فلتر الحملة
    if (selectedAdTypeId != null && opp['AdTypeID'] != selectedAdTypeId) {
      return false;
    }
    
    // فلتر الموظف
    if (selectedEmployeeId != null && opp['EmployeeID'] != selectedEmployeeId) {
      return false;
    }
    
    // فلتر حالة المتابعة
    if (selectedFollowUpStatus != null && opp['FollowUpStatus'] != selectedFollowUpStatus) {
      return false;
    }
    
    // فلتر التاريخ
    if (dateFrom != null) {
      final createdAt = opp['CreatedAt'] != null 
          ? DateTime.parse(opp['CreatedAt']) 
          : null;
      if (createdAt != null && createdAt.isBefore(dateFrom!)) {
        return false;
      }
    }
    if (dateTo != null) {
      final createdAt = opp['CreatedAt'] != null 
          ? DateTime.parse(opp['CreatedAt']) 
          : null;
      if (createdAt != null && createdAt.isAfter(dateTo!)) {
        return false;
      }
    }
    
    return true;
  }).toList();

  return filteredData.cast<Map<String, dynamic>>();
}

Future<void> _loadMoreOpportunities() async {
  if (loadingMore || !hasMore) return;

  setState(() => loadingMore = true);

  currentPage++;
  await _fetchOpportunities(reset: false);

  setState(() => loadingMore = false);
}

  Color _getStageColor(String? colorHex) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (colorHex == null || colorHex.isEmpty) {
      return AppColors.classicText2(isDark);
    }
    try {
      final color = Color(int.parse(colorHex.replaceFirst('#', '0xFF')));
      // لون مرحلة داكن من الخادم يُفتَّح على الأسطح الداكنة حتى
      // تُقرأ الشارة والأيقونة والنص
      if (isDark && color.computeLuminance() < 0.18) {
        return Color.lerp(color, Colors.white, 0.42)!;
      }
      return color;
    } catch (e) {
      return AppColors.classicText2(isDark);
    }
  }

  Color _getFollowUpStatusColor(String? status) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (status) {
      case 'Overdue':
        return AppColors.classicError(isDark);
      case 'Today':
        return AppColors.classicWarning(isDark);
      case 'Tomorrow':
        return AppColors.classicInfo(isDark);
      case 'Upcoming':
        return AppColors.classicSuccess(isDark);
      default:
        return AppColors.classicText2(isDark);
    }
  }

  String _getFollowUpStatusText(String? status) {
    switch (status) {
      case 'Overdue':
        return 'متأخر';
      case 'Today':
        return 'اليوم';
      case 'Tomorrow':
        return 'غداً';
      case 'Upcoming':
        return 'قادم';
      case 'NotSet':
        return 'غير محدد';
      default:
        return '';
    }
  }

  Widget _getStageIconWidget(int? stageId, Color color, {double size = 14}) {
    FaIconData iconData;
    switch (stageId) {
      case 1:
        iconData = FontAwesomeIcons.userPlus;
        break;
      case 2:
        iconData = FontAwesomeIcons.fire;
        break;
      case 3:
        iconData = FontAwesomeIcons.circleCheck;
        break;
      case 4:
        iconData = FontAwesomeIcons.circleXmark;
        break;
      case 5:
        iconData = FontAwesomeIcons.ban;
        break;
      default:
        iconData = FontAwesomeIcons.circle;
    }
    return FaIcon(iconData, size: size, color: color);
  }

  // ── المصدر/المنصة: تسمية عربية موحدة + أيقونة أصلية ──
  // نفس منطق شاشة العملاء المحتملين: القيمة تُطبَّع قبل المطابقة حتى
  // لا تفلت أي صيغة (fb/FB/Facebook كلها «فيسبوك»)، والاختصارات
  // القصيرة تُطابَق بالمساواة الكاملة، وغير المعروف يظهر كما هو.
  ({FaIconData? fa, IconData icon, String label, Color color}) _platformOf(
      String raw) {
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
      return (fa: FontAwesomeIcons.facebookF, icon: Icons.facebook, label: 'فيسبوك', color: const Color(0xFF1877F2));
    if (isAny(['ig']) || has(['instagram', 'insta', 'انستجرام', 'انستا']))
      return (fa: FontAwesomeIcons.instagram, icon: Icons.camera_alt_rounded, label: 'إنستجرام', color: const Color(0xFFE1306C));
    if (isAny(['wa']) || has(['whatsapp', 'واتساب', 'واتس']))
      return (fa: FontAwesomeIcons.whatsapp, icon: Icons.chat_rounded, label: 'واتساب', color: AppColors.whatsapp);
    if (isAny(['tt']) || has(['tiktok', 'تيكتوك']))
      return (fa: FontAwesomeIcons.tiktok, icon: Icons.music_note_rounded, label: 'تيك توك', color: const Color(0xFF111111));
    if (has(['google', 'جوجل', 'قوقل']))
      return (fa: FontAwesomeIcons.google, icon: Icons.search_rounded, label: 'جوجل', color: const Color(0xFF4285F4));
    if (has(['snapchat', 'snap', 'سناب']))
      return (fa: FontAwesomeIcons.snapchat, icon: Icons.camera_rounded, label: 'سناب شات', color: const Color(0xFFB7A600));
    if (isAny(['tg']) || has(['telegram', 'تليجرام', 'تلغرام', 'تليغرام']))
      return (fa: FontAwesomeIcons.telegram, icon: Icons.send_rounded, label: 'تليجرام', color: const Color(0xFF229ED9));
    if (isAny(['yt']) || has(['youtube', 'يوتيوب']))
      return (fa: FontAwesomeIcons.youtube, icon: Icons.play_circle_rounded, label: 'يوتيوب', color: const Color(0xFFFF0000));
    if (isAny(['x', 'xcom']) || has(['twitter', 'تويتر']))
      return (fa: FontAwesomeIcons.xTwitter, icon: Icons.alternate_email_rounded, label: 'إكس', color: const Color(0xFF111111));
    if (has(['showroom', 'معرض', 'زياره']))
      return (fa: FontAwesomeIcons.store, icon: Icons.storefront_rounded, label: 'المعرض', color: AppColors.goldDark);
    if (has(['referral', 'توصيه', 'ترشيح']))
      return (fa: FontAwesomeIcons.userGroup, icon: Icons.people_rounded, label: 'توصية', color: AppColors.info);
    if (isAny(['web']) || has(['website', 'موقع']))
      return (fa: FontAwesomeIcons.globe, icon: Icons.language_rounded, label: 'الموقع الإلكتروني', color: AppColors.navy);
    if (has(['manual', 'يدوي']))
      return (fa: null, icon: Icons.edit_note_rounded, label: 'إدخال يدوي', color: AppColors.navy);
    if (has(['phone', 'call', 'اتصال', 'هاتف', 'مكالمه', 'تليفون']))
      return (fa: null, icon: Icons.call_rounded, label: 'اتصال هاتفي', color: AppColors.navy);
    return (fa: null, icon: Icons.public_rounded, label: raw.trim(), color: AppColors.navy);
  }

  Color _platformColor(
      ({FaIconData? fa, IconData icon, String label, Color color}) pl,
      bool isDark) {
    if (!isDark) return pl.color;
    final lum = pl.color.computeLuminance();
    if (lum < 0.08) return const Color(0xFFF7F1E5);
    if (lum < 0.18) return Color.lerp(pl.color, Colors.white, 0.35)!;
    return pl.color;
  }

  Widget _platformIcon(
      ({FaIconData? fa, IconData icon, String label, Color color}) pl,
      double size,
      bool isDark) {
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

  // تاريخ عربي مقروء في سطر واحد: «21 ديسمبر 2026 • 1:49 ص»
  String _arabicDateTime(dynamic raw) {
    if (raw == null) return '';
    final text = raw.toString().trim();
    if (text.isEmpty) return '';
    DateTime? date = DateTime.tryParse(text.replaceFirst(' ', 'T'));
    if (date == null) {
      final m = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})').firstMatch(text);
      if (m != null) {
        date = DateTime(int.parse(m.group(3)!), int.parse(m.group(1)!),
            int.parse(m.group(2)!));
      }
    }
    if (date == null) return text;
    const months = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
    ];
    final base = '${date.day} ${months[date.month - 1]} ${date.year}';
    if (date.hour == 0 && date.minute == 0) return base;
    final h12 = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final period = date.hour < 12 ? 'ص' : 'م';
    final minute = date.minute.toString().padLeft(2, '0');
    return '$base • $h12:$minute $period';
  }

  // قيمة عربية مقروءة كاملة بدل اختصار K/M الإنجليزي (للعرض فقط؛
  // التصدير يبقى بصيغته الأصلية _formatCurrency).
  String _formatCurrencyDisplay(dynamic amount) {
    if (amount == null) return '';
    final num = double.tryParse(amount.toString()) ?? 0;
    if (num <= 0) return '';
    return '${NumberFormat('#,###', 'en').format(num.round())} ج.م';
  }

  String _txt(dynamic v) => (v ?? '').toString().trim();

  // خلية معلومات موسومة في شبكة الكارت (عمودان، الفارغة مخفية)
  Widget _infoCell({
    required IconData icon,
    required String label,
    required String value,
    bool ltr = false,
    Widget? leading,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leading ??
              Icon(icon,
                  size: 16,
                  color: isDark ? AppColors.goldLight : AppColors.goldDark),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.classicText2(isDark))),
                const SizedBox(height: 1),
                Directionality(
                  textDirection:
                      ltr ? TextDirection.ltr : Directionality.of(context),
                  child: Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: ltr ? TextAlign.right : null,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.classicText(isDark)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // شبكة معلومات موسومة عمودين بخطوط فاصلة، الخلايا الفارغة مخفية
  Widget _infoGrid(List<Widget> cells) {
    if (cells.isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 2) {
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: cells[i]),
            const SizedBox(width: 14),
            Expanded(
                child: i + 1 < cells.length
                    ? cells[i + 1]
                    : const SizedBox.shrink()),
          ],
        ),
      ));
      if (i + 2 < cells.length) {
        rows.add(Divider(
            height: 1,
            color: Theme.of(context)
                .colorScheme
                .outlineVariant
                .withValues(alpha: 0.45)));
      }
    }
    return Column(children: rows);
  }

  // زر إجراء متساوٍ بأيقونة فوق الاسم، الاسم يصغر بدل القص
  Widget _actionButton({
    required Widget icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = color == AppColors.info
        ? AppColors.classicInfo(isDark)
        : color == AppColors.gold
            ? AppColors.classicGold(isDark)
            : color;
    return Material(
      color: filled ? AppColors.navy : ink.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: filled
                    ? AppColors.gold.withValues(alpha: 0.55)
                    : ink.withValues(alpha: 0.3)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: filled ? const Color(0xFFF1EDE2) : ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _makePhoneCall(String? phone) async {
    if (phone == null || phone.isEmpty) {
      _showSnackBar('لا يوجد رقم هاتف', Colors.red);
      return;
    }
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWhatsApp(String? phone) async {
    if (phone == null || phone.isEmpty) {
      _showSnackBar('لا يوجد رقم هاتف', Colors.red);
      return;
    }

    String cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');

    if (cleanPhone.startsWith('00')) {
      cleanPhone = cleanPhone.substring(2);
    } else if (cleanPhone.startsWith('0')) {
      cleanPhone = '20${cleanPhone.substring(1)}';
    } else if (cleanPhone.length == 10 && !cleanPhone.startsWith('20')) {
      cleanPhone = '20$cleanPhone';
    }

    final waUrl = 'https://wa.me/$cleanPhone';

    try {
      final uri = Uri.parse(waUrl);
      bool launched = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!launched) {
        final waUri = Uri.parse('whatsapp://send?phone=$cleanPhone');
        launched = await launchUrl(waUri);

        if (!launched) {
          _showSnackBar('لم يتم العثور على واتساب', Colors.orange);
        }
      }
    } catch (e) {
      debugPrint('❌ WhatsApp Error: $e');
      _showSnackBar('حدث خطأ: $e', Colors.red);
    }
  }

  void _showSnackBar(String message, Color color) {
    AppSnackbar.show(context, message, type: AppSnackbar.typeFor(color), backgroundColor: color);
  }
  
  // حساب عدد الأيام من تاريخ معين
String _formatDaysAgo(String? dateStr) {
  if (dateStr == null) return 'لا يوجد';
  try {
    final date = DateTime.parse(dateStr);
    final now = DateTime.now();
    final difference = now.difference(date).inDays;
    
    if (difference == 0) return 'اليوم';
    if (difference == 1) return 'من يوم';
    if (difference == 2) return 'من يومين';
    if (difference <= 7) return 'من $difference أيام';
    if (difference <= 30) return 'من ${(difference / 7).floor()} أسابيع';
    return 'من ${(difference / 30).floor()} شهور';
  } catch (e) {
    return 'لا يوجد';
  }
}

// تنسيق التاريخ
String _formatDateShort(String? dateStr) {
  if (dateStr == null) return '';
  try {
    final date = DateTime.parse(dateStr);
    return '${date.day}/${date.month}/${date.year}';
  } catch (e) {
    return '';
  }
}

String _getDateRangeForReport() {
  if (dateFrom != null && dateTo != null) {
    return 'من ${_formatDate(dateFrom!)} إلى ${_formatDate(dateTo!)}';
  } else if (dateFrom != null) {
    return 'من ${_formatDate(dateFrom!)}';
  } else if (dateTo != null) {
    return 'إلى ${_formatDate(dateTo!)}';
  } else {
    return 'كل الفترات';
  }
}

String _getFormattedDate() {
  final now = DateTime.now();
  const days = [
    'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس',
    'الجمعة', 'السبت', 'الأحد',
  ];
  const months = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];
  return '${days[now.weekday - 1]}، ${now.day} ${months[now.month - 1]}';
}

// التحقق إذا كانت الفرصة جديدة (أقل من 3 أيام)
bool _isNewOpportunity(String? createdAt) {
  if (createdAt == null) return false;
  try {
    final date = DateTime.parse(createdAt);
    final now = DateTime.now();
    final difference = now.difference(date).inDays;
      return difference <= 3;
    } catch (e) {
      return false;
    }
  }
  String _formatCurrency(dynamic amount) {
    if (amount == null) return '0 ج.م';
    final num = double.tryParse(amount.toString()) ?? 0;
    if (num >= 1000000) {
      return '${(num / 1000000).toStringAsFixed(1)}M ج.م';
    } else if (num >= 1000) {
      return '${(num / 1000).toStringAsFixed(1)}K ج.م';
    }
    return '${num.toInt()} ج.م';
  }

String _formatDate(DateTime date) {
  return '${date.day}/${date.month}/${date.year}';
}

// ✅ جديد - للـ API
String _formatDateForApi(DateTime date) {
  final year = date.year.toString();
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

  // ✅ اختيار التاريخ
// ✅ اختيار التاريخ - النسخة المصححة
Future<void> _selectDate(BuildContext context, bool isFromDate, StateSetter setModalState) async {
  final DateTime initialDate = isFromDate 
      ? (dateFrom ?? DateTime.now()) 
      : (dateTo ?? DateTime.now());
  
  final DateTime? picked = await showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: DateTime(2020),
    lastDate: DateTime.now().add(const Duration(days: 365)),
    builder: (context, child) {
      return Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            primary: AppColors.gold,
            onPrimary: AppColors.navy,
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.gold,
            ),
          ),
        ),
        child: child!,
      );
    },
  );

  if (picked != null) {
    setModalState(() {
      if (isFromDate) {
        dateFrom = picked;
        if (dateTo != null && dateFrom!.isAfter(dateTo!)) {
          dateTo = dateFrom;
        }
      } else {
        dateTo = picked;
        if (dateFrom != null && dateTo!.isBefore(dateFrom!)) {
          dateFrom = dateTo;
        }
      }
    });
  }
}

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: 'frmManamgerSales'),
      backgroundColor: isDark
          ? const Color(0xFF0B192B)
          : const Color(0xFFF7F1E5),
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: loading
                ? const AppLoading(message: 'جاري تحميل الفرص...')
                : RefreshIndicator(
                    onRefresh: _loadData,
                    color: AppColors.gold,
                    child: CustomScrollView(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics()),
                      slivers: [
                        SliverToBoxAdapter(
                            child: StaggeredReveal(
                                index: 0, child: _buildSummaryCards())),
                        SliverToBoxAdapter(
                            child: StaggeredReveal(
                                index: 1, child: _buildStageTiles())),
                        SliverToBoxAdapter(
                            child: StaggeredReveal(
                                index: 2, child: _buildSearchAndSort())),
                        SliverToBoxAdapter(
                            child: StaggeredReveal(
                                index: 3, child: _buildViewSwitcher())),
                        if (_activeFiltersCount > 0)
                          SliverToBoxAdapter(child: _buildActiveFiltersBar()),
                        if (opportunities.isEmpty)
                          SliverFillRemaining(
                              hasScrollBody: false, child: _buildEmptyState())
                        else if (_viewMode == 'grid')
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            sliver: SliverGrid(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                mainAxisExtent: _gridCardHeight(context),
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (context, index) => StaggeredReveal(
                                    index: index,
                                    child: _buildGridCard(
                                        opportunities[index], index)),
                                childCount: opportunities.length,
                              ),
                            ),
                          )
                        else
                          SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => StaggeredReveal(
                                index: index,
                                child: _viewMode == 'compact'
                                    ? _buildCompactRow(
                                        opportunities[index], index)
                                    : _buildOpportunityCard(
                                        opportunities[index], index),
                              ),
                              childCount: opportunities.length,
                            ),
                          ),
                        if (loadingMore)
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child: Center(
                                child: CircularProgressIndicator(
                                    color: AppColors.gold),
                              ),
                            ),
                          ),
                        const SliverToBoxAdapter(child: SizedBox(height: 90)),
                      ],
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: _buildFAB(),
    );
  }

  double _gridCardHeight(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return 268 * scale.clamp(1.0, 1.35);
  }

  // ✅ شريط الفلاتر النشطة — كامل: مرحلة وبحث وترتيب وباقي الفلاتر
  Widget _buildActiveFiltersBar() {
    String nameOf(List<dynamic> list, String idKey, int? id, String nameKey) {
      if (id == null) return '';
      final found = list.firstWhere((e) => e[idKey] == id,
          orElse: () => <String, dynamic>{});
      return _txt(found[nameKey]);
    }

    const sortLabels = {
      'newest': 'الأحدث أولاً',
      'oldest': 'الأقدم أولاً',
      'value_high': 'القيمة (الأعلى)',
      'value_low': 'القيمة (الأقل)',
      'name': 'الاسم (أ → ي)',
      'stage': 'حسب المرحلة',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (searchQuery.isNotEmpty)
              _buildActiveFilterChip('بحث: $searchQuery', Icons.search_rounded,
                  () {
                _searchController.clear();
                setState(() => searchQuery = '');
                _fetchOpportunities();
              }),
            if (selectedStageId != null)
              _buildActiveFilterChip(
                  nameOf(stages, 'StageID', selectedStageId, 'StageNameAr')
                          .isNotEmpty
                      ? nameOf(
                          stages, 'StageID', selectedStageId, 'StageNameAr')
                      : nameOf(stages, 'StageID', selectedStageId, 'StageName'),
                  Icons.stairs_rounded, () {
                setState(() => selectedStageId = null);
                _fetchOpportunities();
                _fetchSummary();
              }),
            if (sortBy != null)
              _buildActiveFilterChip(
                  sortLabels[sortBy] ?? sortBy!, Icons.sort_rounded, () {
                setState(() => sortBy = null);
                _fetchOpportunities();
              }),
            if (dateFrom != null || dateTo != null)
              _buildActiveFilterChip(
                '${dateFrom != null ? _arabicDateTime(dateFrom!.toIso8601String()) : '...'} - ${dateTo != null ? _arabicDateTime(dateTo!.toIso8601String()) : '...'}',
                Icons.calendar_month_rounded,
                () {
                  setState(() {
                    dateFrom = null;
                    dateTo = null;
                  });
                  _fetchOpportunities();
                  _fetchSummary();
                },
              ),
            if (selectedEmployeeId != null)
              _buildActiveFilterChip(
                nameOf(employees, 'EmployeeID', selectedEmployeeId, 'FullName'),
                Icons.person_rounded,
                () {
                  setState(() => selectedEmployeeId = null);
                  _fetchOpportunities();
                  _fetchSummary();
                },
              ),
            if (selectedAdTypeId != null)
              _buildActiveFilterChip(
                nameOf(adTypes, 'AdTypeID', selectedAdTypeId, 'AdTypeName'),
                Icons.campaign_rounded,
                () {
                  setState(() => selectedAdTypeId = null);
                  _fetchOpportunities();
                  _fetchSummary();
                },
              ),
            if (selectedFollowUpStatus != null)
              _buildActiveFilterChip(
                _getFollowUpStatusText(selectedFollowUpStatus),
                Icons.schedule_rounded,
                () {
                  setState(() => selectedFollowUpStatus = null);
                  _fetchOpportunities();
                },
              ),
            if (selectedSourceId != null)
              _buildActiveFilterChip(
                _platformOf(nameOf(sources, 'SourceID', selectedSourceId,
                        'SourceNameAr')
                    .isNotEmpty
                    ? nameOf(
                        sources, 'SourceID', selectedSourceId, 'SourceNameAr')
                    : nameOf(
                        sources, 'SourceID', selectedSourceId, 'SourceName'))
                    .label,
                Icons.share_rounded,
                () {
                  setState(() => selectedSourceId = null);
                  _fetchOpportunities();
                  _fetchSummary();
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveFilterChip(
      String label, IconData icon, VoidCallback onRemove) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsetsDirectional.only(end: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 13,
              color: isDark ? AppColors.goldLight : AppColors.goldDark),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark)),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: () {
              AppHaptics.selection();
              onRemove();
            },
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.close,
                  size: 12,
                  color: isDark ? AppColors.goldLight : AppColors.goldDark),
            ),
          ),
        ],
      ),
    );
  }

  // هيدر كحلي مدمج بعنوان موحد «متابعة الفرص»، وأزرار الهيدر القديمة
  // مجمعة في زر قائمة واحد يفتح ورقة منظمة بنفس الصلاحيات والوجهات.
  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navyLight, AppColors.navy, AppColors.navyDark],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 14),
          child: Row(
            children: [
              const AppDrawerMenuButton(),
              Expanded(
                child: Column(
                  children: [
                    const Text(
                      'متابعة الفرص',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: Color(0xFFF1EDE2),
                          fontSize: 17,
                          fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      width: 44,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _getFormattedDate(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Color(0xFFB5C0D0), fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'إجراءات الفرص',
                icon: const Icon(Icons.more_vert_rounded,
                    color: Color(0xFFF1EDE2)),
                onPressed: _showHeaderActionsSheet,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showHeaderActionsSheet() {
    AppHaptics.tap();
    final perms = PermissionService();
    final canViewClosure =
        perms.isAdmin || perms.isSalesManager || perms.isGeneralManager;
    final canViewRecovery = perms.canViewLostRecovery;
    final canViewGeneralTasks = perms.isAdmin ||
        perms.isGeneralManager ||
        perms.isAccountManager ||
        perms.canView(FormNames.generalTasks);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget action(IconData icon, String label, VoidCallback onTap) {
      return ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon,
              size: 20,
              color: isDark ? AppColors.goldLight : AppColors.goldDark),
        ),
        title: Text(label,
            style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AppColors.classicText(isDark))),
        onTap: () {
          AppHaptics.tap();
          Navigator.pop(context);
          onTap();
        },
      );
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF172B49) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('إجراءات الفرص',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.classicText(isDark))),
              ),
              const SizedBox(height: 8),
              if (canViewGeneralTasks)
                action(Icons.assignment_turned_in_rounded, 'التكليفات العامة',
                    () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => GeneralTasksScreen(
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  );
                }),
              if (canViewRecovery)
                action(Icons.restart_alt_rounded, 'استرداد الفرص الخاسرة', () {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => LostRecoveryScreen(
                              userId: widget.userId,
                              username: widget.username)));
                }),
              if (canViewClosure)
                action(Icons.admin_panel_settings_rounded,
                    'طلبات موافقة الإغلاق', () {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ClosureApprovalRequestsScreen(
                              userId: widget.userId,
                              username: widget.username)));
                }),
              Divider(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.5)),
              action(Icons.table_view_rounded, 'تصدير Excel', _exportToExcel),
              action(Icons.picture_as_pdf_rounded, 'تصدير PDF', _exportToPDF),
              action(Icons.print_rounded, 'طباعة', _printReport),
            ],
          ),
        ),
      ),
    );
  }

// ===================================
// 🎠 Summary Carousel
// ===================================
// ===================================
// 🎠 Summary Carousel (New Design)
// ===================================

Widget _buildSummaryCards() {
  if (summary.isEmpty) return const SizedBox.shrink();
  final stats = summary['stats'] ?? {};
  final topSources = summary['topSources'] as List? ?? [];
  final topCampaigns = summary['topCampaigns'] as List? ?? [];
  
  return Column(
    children: [
      SizedBox(
        // ارتفاع متناسب مع مقياس خط الإعدادات الفعلي حتى لا يفيض
        // عند الخط الكبير (كان مقصوصًا عند 1.35 ففاض المحتوى)
        height: 214 *
            (MediaQuery.textScalerOf(context).scale(14) / 14)
                .clamp(1.0, 1.9),
        child: PageView(
          controller: _summaryPageController,
          onPageChanged: (index) => setState(() => _currentSummaryPage = index),
          children: [
            // 1️⃣ نظرة عامة (الذهب والأسود)
            _buildArtisticCard(
              title: 'نظرة عامة',
              icon: FontAwesomeIcons.chartPie,
              gradientColors: AppGradients.identityHeader,
              accentColor: AppColors.gold,
              content: Column(
                children: [
                  _buildRow('الكل', '${stats['totalOpportunities'] ?? 0}'),
                  _buildRow('جدد هذا الشهر', '${stats['newThisMonth'] ?? 0}'),
                  const Divider(color: Colors.white24),
                  _buildRow('القيمة المتوقعة', _formatCurrencyDisplay(stats['totalExpectedValue']), isValueBold: true, valueColor: AppColors.gold),
                ],
              ),
            ),

           // 2️⃣ المتابعة والاهتمام
_buildArtisticCard(
  title: 'المتابعة والاهتمام',
  icon: FontAwesomeIcons.listCheck,
  gradientColors: [AppColors.navyDark, AppColors.navyLight],
  accentColor: AppColors.gold,
  content: Column(
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Expanded(child: _buildMiniStat('محتمل (Lead)', '${stats['leadCount'] ?? 0}', Colors.white)),
          Expanded(child: _buildMiniStat('مهتم', '${stats['potentialCount'] ?? 0}', AppColors.goldLight)),
          Expanded(child: _buildMiniStat('عالي الاهتمام', '${stats['highInterestCount'] ?? 0}', AppColors.errorLight)),
        ],
      ),
      const SizedBox(height: 8),
      const Divider(color: Colors.white10, height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Expanded(child: _buildMiniStat('اليوم', '${stats['todayCount'] ?? 0}', AppColors.successLight)),
          Expanded(child: _buildMiniStat('متأخرة', '${stats['overdueCount'] ?? 0}', AppColors.errorLight)),
        ],
      ),
    ],
  ),
),

            // 3️⃣ المصادر (البنفسجي والأسود)
            _buildArtisticCard(
              title: 'أهم المصادر',
              icon: FontAwesomeIcons.shareNodes,
              gradientColors: [AppColors.navy, AppColors.navyLight],
              accentColor: AppColors.gold,
              content: Column(
                children: [
                  if (topSources.isEmpty)
                    const Center(child: Text('لا توجد بيانات', style: TextStyle(color: Colors.white70)))
                  else
                    ...topSources.take(3).map((s) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          _platformIcon(_platformOf(_txt(s['name'])), 16, true),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_platformOf(_txt(s['name'])).label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFF1EDE2), fontSize: 12))),
                          const SizedBox(width: 8),
                          FittedBox(fit: BoxFit.scaleDown, child: Text('${s['count']}', maxLines: 1, style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                        ],
                      ),
                    )),
                ],
              ),
            ),

            // 4️⃣ الأداء (الأخضر والأسود)
            _buildArtisticCard(
              title: 'الأداء والتحويل',
              icon: FontAwesomeIcons.trophy,
              gradientColors: [AppColors.navyDark, AppColors.navy],
              accentColor: AppColors.gold,
              content: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Expanded(child: _buildMiniStat('مكسبة', '${stats['wonCount'] ?? 0}', Colors.white)),
                      Expanded(child: _buildMiniStat('خسارة', '${stats['lostCount'] ?? 0}', Colors.white70)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildWinRateBar(stats['wonCount'] ?? 0, (stats['wonCount'] ?? 0) + (stats['lostCount'] ?? 0)),
                ],
              ),
            ),
            // 5️⃣ كارت الحملات الإعلانية
_buildArtisticCard(
  title: 'أهم الحملات',
  icon: FontAwesomeIcons.bullhorn,
  gradientColors: [AppColors.navyLight, AppColors.navy],
  accentColor: AppColors.gold,
  content: Column(
    children: [
      if (topCampaigns.isEmpty)
        const Center(child: Text('لا توجد بيانات', style: TextStyle(color: Colors.white70)))
      else
        ...topCampaigns.take(3).map((c) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              const FaFaIcon(FontAwesomeIcons.rectangleAd, color: Colors.white70, size: 16),
              const SizedBox(width: 8),
              Expanded(child: Text(c['name'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 12))),
              const SizedBox(width: 8),
              FittedBox(fit: BoxFit.scaleDown, child: Text('${c['count']}', maxLines: 1, style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
            ],
          ),
        )),
    ],
  ),
),
          ],
        ),
      ),
      const SizedBox(height: 12),
      // المؤشر (Dots)
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(5, (index) => AnimatedContainer(duration: const Duration(milliseconds: 300), margin: const EdgeInsets.symmetric(horizontal: 4), height: 6, width: _currentSummaryPage == index ? 24 : 6, decoration: BoxDecoration(color: _currentSummaryPage == index ? AppColors.gold : Theme.of(context).colorScheme.outlineVariant, borderRadius: BorderRadius.circular(3)))),
      ),
      const SizedBox(height: 20),
    ],
  );
}

// 🔧 دوال التصميم الجديدة

Widget _buildArtisticCard({
  required String title,
  required dynamic icon,
  required List<Color> gradientColors,
  required Color accentColor,
  required Widget content,
}) {
  // نفس فكرة كروت الرئيسية المالية: كحلي متدرج موحد لكل كروت
  // الكاروسيل، حد ذهبي، عنوان كريمي وأيقونة ذهبية، خط ذهبي فاصل.
  return Container(
    margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: AppGradients.identityHeader,
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
      ),
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 6))
      ],
      border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10)),
              child: compatIcon(icon, size: 16, color: AppColors.goldLight),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Color(0xFFF1EDE2),
                      fontSize: 15,
                      fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: 36,
          height: 3,
          decoration: BoxDecoration(
              color: AppColors.gold, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: MediaQuery.sizeOf(context).width * 0.93 - 64,
              child: content,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _buildRow(String label, String value, {bool isValueBold = false, Color valueColor = Colors.white}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xCCF1EDE2), fontSize: 13)),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerEnd,
            child: isValueBold
                ? AmountText(value: value, size: 15, color: valueColor)
                : Text(value,
                    maxLines: 1,
                    style: TextStyle(
                        color: valueColor,
                        fontSize: 17,
                        fontWeight: FontWeight.w900)),
          ),
        ),
      ],
    ),
  );
}

Widget _buildMiniStat(String label, String value, Color color) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(value,
            maxLines: 1,
            style: TextStyle(
                color: color,
                fontSize: 24,
                fontWeight: FontWeight.w900,
                height: 1.1)),
      ),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label,
            maxLines: 1,
            style: const TextStyle(color: Color(0xB3F1EDE2), fontSize: 11)),
      ),
    ],
  );
}

// 🔧 الدوال المساعدة للكروت

Widget _buildWinRateBar(int won, int total) {
  double rate = total == 0 ? 0 : (won / total);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text('نسبة النجاح',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white70, fontSize: 12)),
          ),
          const SizedBox(width: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${(rate * 100).toStringAsFixed(1)}%',
                maxLines: 1,
                style: TextStyle(
                    color: AppColors.successLight,
                    fontSize: 13,
                    fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Stack(
        children: [
          Container(height: 8, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4))),
          FractionallySizedBox(widthFactor: rate, child: Container(height: 8, decoration: BoxDecoration(color: AppColors.successLight, borderRadius: BorderRadius.circular(4)))),
        ],
      ),
    ],
  );
}

  // بلاطات مرحلة بأعداد هي الفلتر نفسه (العدد من ملخص الخادم عند
  // مطابقة اسم المرحلة، وبلا عدد عند عدم المطابقة — لا أرقام مخترعة)
  int? _stageCount(dynamic stage) {
    final stats = summary['stats'] ?? {};
    final name = _txt(stage['StageNameAr'] ?? stage['StageName']);
    int? v(dynamic x) => x == null ? null : int.tryParse(x.toString());
    // عدد حقيقي لكل مرحلة إن أرسله الخادم أصلًا: في كائن المرحلة
    // نفسه أو في تجميع مراحل داخل الملخص — قراءة فقط، لا اختراع.
    for (final key in const [
      'Count',
      'count',
      'OpportunityCount',
      'opportunityCount',
      'Total',
      'total',
      'TotalCount',
      'totalCount',
    ]) {
      final own = v(stage[key]);
      if (own != null) return own;
    }
    for (final source in [summary, stats]) {
      for (final key in const [
        'stageCounts',
        'StageCounts',
        'byStage',
        'stages',
        'Stages',
      ]) {
        final group = source[key];
        if (group is Map) {
          final byId = v(group['${stage['StageID']}'] ??
              group[stage['StageID']] ??
              group[name]);
          if (byId != null) return byId;
        } else if (group is List) {
          for (final item in group) {
            if (item is Map &&
                ('${item['StageID'] ?? item['stageId']}' ==
                        '${stage['StageID']}' ||
                    _txt(item['StageNameAr'] ??
                            item['StageName'] ??
                            item['name']) ==
                        name)) {
              final found = v(item['Count'] ??
                  item['count'] ??
                  item['Total'] ??
                  item['total']);
              if (found != null) return found;
            }
          }
        }
      }
    }
    if (name.contains('عالي')) return v(stats['highInterestCount']);
    if (name.contains('مهتم')) return v(stats['potentialCount']);
    if (name.contains('محتمل') || name.contains('جديد')) {
      return v(stats['leadCount']);
    }
    if (name.contains('مكسب') || name.contains('ناجح') || name.contains('مغلق')) {
      return v(stats['wonCount']);
    }
    if (name.contains('خسارة') || name.contains('خاسر') || name.contains('ملغي')) {
      return v(stats['lostCount']);
    }
    return null;
  }

  Widget _buildStageTiles() {
    if (stages.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final total = (summary['stats'] ?? {})['totalOpportunities'];
    // صف واحد متناسق: كل البلاطات نفس الارتفاع والعرض والشكل
    // والمحاذاة، والعدد له سطر محجوز دائمًا حتى لا تتفاوت
    // الارتفاعات بين مرحلة لها عدد ومرحلة بلا عدد.
    final scale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.35);
    Widget tile(int? stageId, String label, Color color, int? count) {
      final selected = selectedStageId == stageId;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Material(
          color: selected
              ? AppColors.navy
              : (isDark ? const Color(0xFF172B49) : Colors.white),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: () {
              AppHaptics.selection();
              setState(() => selectedStageId = selected ? null : stageId);
              _fetchOpportunities();
              _fetchSummary();
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: 104 * scale,
              height: 68 * scale,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: selected
                        ? AppColors.gold
                        : Theme.of(context)
                            .colorScheme
                            .outlineVariant
                            .withValues(alpha: 0.6)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration:
                            BoxDecoration(color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label,
                              maxLines: 1,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: selected
                                      ? const Color(0xFFF1EDE2)
                                      : AppColors.classicText(isDark))),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(count == null ? '' : '$count',
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 16,
                          height: 1.1,
                          fontWeight: FontWeight.w900,
                          color: count == null
                              ? (selected
                                  ? const Color(0x80F1EDE2)
                                  : AppColors.classicText2(isDark))
                              : (selected
                                  ? AppColors.goldLight
                                  : (isDark
                                      ? AppColors.goldLight
                                      : AppColors.goldDark)))),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tile(null, 'الكل', AppColors.gold,
                total == null ? null : int.tryParse(total.toString())),
            ...stages.map((stage) => tile(
                  stage['StageID'],
                  _txt(stage['StageNameAr'] ?? stage['StageName']),
                  _getStageColor(stage['StageColor']),
                  _stageCount(stage),
                )),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchAndSort() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget squareButton({
      required IconData icon,
      required bool active,
      required VoidCallback onTap,
      int badge = 0,
      required String tooltip,
    }) {
      return Tooltip(
        message: tooltip,
        child: Material(
          color: active
              ? AppColors.navy
              : (isDark ? const Color(0xFF172B49) : Colors.white),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: () {
              AppHaptics.tap();
              onTap();
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: active
                        ? AppColors.gold
                        : Theme.of(context)
                            .colorScheme
                            .outlineVariant
                            .withValues(alpha: 0.6)),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(icon,
                      size: 21,
                      color: active
                          ? AppColors.goldLight
                          : (isDark
                              ? AppColors.goldLight
                              : AppColors.goldDark)),
                  if (badge > 0)
                    PositionedDirectional(
                      top: 5,
                      end: 5,
                      child: Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: const BoxDecoration(
                            color: AppColors.gold, shape: BoxShape.circle),
                        child: Text('$badge',
                            style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                color: AppColors.navy)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchController,
              style: TextStyle(color: AppColors.classicText(isDark)),
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم أو رقم الهاتف...',
                hintStyle:
                    TextStyle(color: AppColors.classicText2(isDark)),
                prefixIcon: Icon(Icons.search_rounded,
                    color:
                        isDark ? AppColors.goldLight : AppColors.goldDark),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear_rounded,
                            color: AppColors.classicText2(isDark)),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => searchQuery = '');
                          _fetchOpportunities();
                        },
                      )
                    : null,
                filled: true,
                fillColor: isDark ? const Color(0xFF172B49) : Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(
                      color: Theme.of(context)
                          .colorScheme
                          .outlineVariant
                          .withValues(alpha: 0.6)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(
                      color: Theme.of(context)
                          .colorScheme
                          .outlineVariant
                          .withValues(alpha: 0.6)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide:
                      const BorderSide(color: AppColors.gold, width: 1.4),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              ),
              onChanged: (value) {
                setState(() => searchQuery = value);
                _debounceTimer?.cancel();
                _debounceTimer = Timer(const Duration(milliseconds: 500), () {
                  _fetchOpportunities();
                });
              },
            ),
          ),
          const SizedBox(width: 9),
          squareButton(
            icon: Icons.tune_rounded,
            active: _activeFiltersCount > 0,
            badge: _activeFiltersCount,
            tooltip: 'الفلاتر',
            onTap: _showFilterBottomSheet,
          ),
          const SizedBox(width: 9),
          squareButton(
            icon: Icons.sort_rounded,
            active: sortBy != null,
            tooltip: 'الترتيب',
            onTap: _showSortBottomSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildViewSwitcher() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget option(String mode, IconData icon, String label) {
      final selected = _viewMode == mode;
      return Expanded(
        child: Material(
          color: selected
              ? (isDark
                  ? AppColors.gold.withValues(alpha: 0.22)
                  : AppColors.navy)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            onTap: () => _setViewMode(mode),
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon,
                      size: 16,
                      color: selected
                          ? AppColors.goldLight
                          : AppColors.classicText2(isDark)),
                  const SizedBox(width: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: selected
                                ? (isDark
                                    ? AppColors.goldLight
                                    : const Color(0xFFF1EDE2))
                                : AppColors.classicText2(isDark))),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Text('طريقة العرض',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText2(isDark))),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF172B49) : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  option('cards', Icons.view_agenda_rounded, 'كروت'),
                  option('grid', Icons.grid_view_rounded, 'شبكة'),
                  option('compact', Icons.view_list_rounded, 'مضغوط'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _oppCells(dynamic opportunity, {bool rich = true}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cells = <Widget>[];
    void add(Widget? cell) {
      if (cell != null) cells.add(cell);
    }

    final phone = _txt(opportunity['Phone1']);
    if (phone.isNotEmpty) {
      add(_infoCell(
          icon: Icons.phone_rounded, label: 'الهاتف', value: phone, ltr: true));
    }
    final employee = _txt(opportunity['EmployeeName']);
    if (employee.isNotEmpty) {
      add(_infoCell(
          icon: Icons.person_rounded, label: 'المسؤول', value: employee));
    }
    final sourceRaw =
        _txt(opportunity['SourceName'] ?? opportunity['SourceNameAr']);
    if (sourceRaw.isNotEmpty) {
      final pl = _platformOf(sourceRaw);
      add(_infoCell(
        icon: Icons.share_rounded,
        label: 'المصدر',
        value: pl.label,
        leading: _platformIcon(pl, 17, isDark),
      ));
    }
    final campaign = _txt(opportunity['AdTypeName']);
    if (campaign.isNotEmpty) {
      add(_infoCell(
          icon: Icons.campaign_rounded, label: 'الحملة', value: campaign));
    }
    if (rich) {
      final product = _txt(opportunity['InterestedProduct']);
      if (product.isNotEmpty) {
        add(_infoCell(
            icon: Icons.inventory_2_rounded,
            label: 'المنتج',
            value: product));
      }
      final value = _formatCurrencyDisplay(opportunity['ExpectedValue']);
      if (value.isNotEmpty) {
        add(_infoCell(
            icon: Icons.payments_rounded,
            label: 'القيمة المتوقعة',
            value: value));
      }
      final first = _arabicDateTime(opportunity['FirstContactDate']);
      if (first.isNotEmpty) {
        add(_infoCell(
            icon: Icons.calendar_month_rounded,
            label: 'أول تواصل',
            value: first));
      }
      final last = _arabicDateTime(opportunity['LastContactDate']);
      if (last.isNotEmpty) {
        final ago = _formatDaysAgo(opportunity['LastContactDate']);
        add(_infoCell(
            icon: Icons.history_rounded,
            label: 'آخر تواصل',
            value: ago == 'لا يوجد' ? last : '$last • $ago'));
      }
      final count = opportunity['InteractionCount'];
      if (count != null) {
        add(_infoCell(
            icon: Icons.forum_rounded,
            label: 'عدد التواصلات',
            value: '$count'));
      }
    }
    return cells;
  }

  Widget _stageBadge(dynamic opportunity) {
    final stageColor = _getStageColor(opportunity['StageColor']);
    final label =
        _txt(opportunity['StageNameAr'] ?? opportunity['StageName']);
    if (label.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: stageColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: stageColor.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _getStageIconWidget(opportunity['StageID'], stageColor, size: 12),
          const SizedBox(width: 5),
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: stageColor)),
          ),
        ],
      ),
    );
  }

  Widget _followUpBadge(dynamic opportunity) {
    final status = opportunity['FollowUpStatus'];
    if (status == null || status == 'NotSet') {
      return const SizedBox.shrink();
    }
    final color = _getFollowUpStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
              status == 'Overdue'
                  ? Icons.history_rounded
                  : Icons.schedule_rounded,
              size: 12,
              color: color),
          const SizedBox(width: 5),
          Text(_getFollowUpStatusText(status),
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }

  Widget _avatar(dynamic opportunity, double size) {
    final name = _txt(opportunity['ClientName']);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: AppColors.gold, width: 1.4),
      ),
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? '؟' : name.characters.first,
        style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.w900,
            color: AppColors.goldLight),
      ),
    );
  }

  Widget _oppActions(dynamic opportunity) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Expanded(
          child: _actionButton(
            icon: Icon(Icons.call_rounded,
                size: 18, color: AppColors.classicInfo(isDark)),
            label: 'اتصال',
            color: AppColors.info,
            onTap: () => _makePhoneCall(opportunity['Phone1']),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _actionButton(
            icon: const FaIcon(FontAwesomeIcons.whatsapp,
                size: 18, color: AppColors.whatsapp),
            label: 'واتساب',
            color: AppColors.whatsapp,
            onTap: () => _openWhatsApp(opportunity['Phone1']),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _actionButton(
            icon: Icon(Icons.add_comment_rounded,
                size: 18, color: AppColors.classicGold(isDark)),
            label: 'تواصل',
            color: AppColors.gold,
            onTap: () => _openAddInteraction(opportunity),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _actionButton(
            icon: const Icon(Icons.info_rounded,
                size: 18, color: AppColors.goldLight),
            label: 'التفاصيل',
            color: AppColors.gold,
            filled: true,
            onTap: () => _openOpportunityDetails(opportunity),
          ),
        ),
      ],
    );
  }

  Widget _buildOpportunityCard(dynamic opportunity, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stageColor = _getStageColor(opportunity['StageColor']);
    return Dismissible(
      key: Key(opportunity['OpportunityID'].toString()),
      background: _buildSwipeBackground(
          AppColors.info, Icons.call_rounded, 'اتصال', Alignment.centerRight),
      secondaryBackground: _buildSwipeBackground(AppColors.whatsapp,
          FontAwesomeIcons.whatsapp, 'واتساب', Alignment.centerLeft),
      confirmDismiss: (direction) async {
        AppHaptics.tap();
        if (direction == DismissDirection.startToEnd) {
          _makePhoneCall(opportunity['Phone1']);
        } else {
          _openWhatsApp(opportunity['Phone1']);
        }
        return false;
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Material(
          color: isDark ? const Color(0xFF172B49) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: () {
              AppHaptics.tap();
              _openOpportunityDetails(opportunity);
            },
            borderRadius: BorderRadius.circular(20),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.55)),
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 4,
                      decoration: BoxDecoration(
                        color: stageColor,
                        borderRadius: const BorderRadiusDirectional.only(
                          topStart: Radius.circular(20),
                          bottomStart: Radius.circular(20),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _avatar(opportunity, 46),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              _txt(opportunity['ClientName'])
                                                      .isEmpty
                                                  ? 'بدون اسم'
                                                  : _txt(opportunity[
                                                      'ClientName']),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: AppColors.classicText(
                                                      isDark)),
                                            ),
                                          ),
                                          if (_isNewOpportunity(
                                              opportunity['CreatedAt'])) ...[
                                            const SizedBox(width: 6),
                                            StatusBadge(
                                                label: 'جديد',
                                                color: AppColors.success,
                                                small: true),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 7,
                                        runSpacing: 6,
                                        children: [
                                          _stageBadge(opportunity),
                                          _followUpBadge(opportunity),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Divider(
                                height: 1,
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant
                                    .withValues(alpha: 0.45)),
                            _infoGrid(_oppCells(opportunity)),
                            const SizedBox(height: 10),
                            _oppActions(opportunity),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridCard(dynamic opportunity, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stageColor = _getStageColor(opportunity['StageColor']);
    final phone = _txt(opportunity['Phone1']);
    final sourceRaw =
        _txt(opportunity['SourceName'] ?? opportunity['SourceNameAr']);
    final pl = sourceRaw.isEmpty ? null : _platformOf(sourceRaw);
    final value = _formatCurrencyDisplay(opportunity['ExpectedValue']);
    Widget line(IconData icon, String text, {bool ltr = false}) {
      if (text.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Row(
          children: [
            Icon(icon,
                size: 13,
                color: isDark ? AppColors.goldLight : AppColors.goldDark),
            const SizedBox(width: 6),
            Expanded(
              child: Directionality(
                textDirection:
                    ltr ? TextDirection.ltr : Directionality.of(context),
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: ltr ? TextAlign.right : null,
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.classicText(isDark))),
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      color: isDark ? const Color(0xFF172B49) : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          _openOpportunityDetails(opportunity);
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.55)),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: stageColor,
                    borderRadius: const BorderRadiusDirectional.only(
                      topStart: Radius.circular(18),
                      bottomStart: Radius.circular(18),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(11),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _avatar(opportunity, 36),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _txt(opportunity['ClientName']).isEmpty
                                    ? 'بدون اسم'
                                    : _txt(opportunity['ClientName']),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.classicText(isDark)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          children: [
                            _stageBadge(opportunity),
                            _followUpBadge(opportunity),
                          ],
                        ),
                        line(Icons.phone_rounded, phone, ltr: true),
                        line(Icons.person_rounded,
                            _txt(opportunity['EmployeeName'])),
                        if (pl != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Row(
                              children: [
                                _platformIcon(pl, 14, isDark),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(pl.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color:
                                              AppColors.classicText(isDark))),
                                ),
                              ],
                            ),
                          ),
                        line(Icons.campaign_rounded,
                            _txt(opportunity['AdTypeName'])),
                        line(Icons.inventory_2_rounded,
                            _txt(opportunity['InterestedProduct'])),
                        line(Icons.payments_rounded, value),
                        line(Icons.history_rounded,
                            _arabicDateTime(opportunity['LastContactDate'])),
                        const Spacer(),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _actionButton(
                                icon: Icon(Icons.call_rounded,
                                    size: 16,
                                    color: AppColors.classicInfo(isDark)),
                                label: 'اتصال',
                                color: AppColors.info,
                                onTap: () =>
                                    _makePhoneCall(opportunity['Phone1']),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: _actionButton(
                                icon: const FaIcon(FontAwesomeIcons.whatsapp,
                                    size: 16, color: AppColors.whatsapp),
                                label: 'واتساب',
                                color: AppColors.whatsapp,
                                onTap: () =>
                                    _openWhatsApp(opportunity['Phone1']),
                              ),
                            ),
                          ],
                        ),
                      ],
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

  Widget _buildCompactRow(dynamic opportunity, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stageColor = _getStageColor(opportunity['StageColor']);
    final phone = _txt(opportunity['Phone1']);
    final sourceRaw =
        _txt(opportunity['SourceName'] ?? opportunity['SourceNameAr']);
    final pl = sourceRaw.isEmpty ? null : _platformOf(sourceRaw);
    final sub = [
      _txt(opportunity['StageNameAr'] ?? opportunity['StageName']),
      _txt(opportunity['EmployeeName']),
      _formatCurrencyDisplay(opportunity['ExpectedValue']),
    ].where((e) => e.isNotEmpty).join(' • ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 5),
      child: Material(
        color: isDark ? const Color(0xFF172B49) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () {
            AppHaptics.tap();
            _openOpportunityDetails(opportunity);
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.55)),
            ),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 44,
                  decoration: BoxDecoration(
                      color: stageColor,
                      borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 10),
                _avatar(opportunity, 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _txt(opportunity['ClientName']).isEmpty
                                  ? 'بدون اسم'
                                  : _txt(opportunity['ClientName']),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.classicText(isDark)),
                            ),
                          ),
                          if (pl != null) ...[
                            const SizedBox(width: 6),
                            _platformIcon(pl, 15, isDark),
                          ],
                          const SizedBox(width: 6),
                          _followUpBadge(opportunity),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (phone.isNotEmpty) ...[
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(phone,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.classicText2(isDark))),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.classicText2(isDark))),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'اتصال',
                  icon: Icon(Icons.call_rounded,
                      size: 19, color: AppColors.classicInfo(isDark)),
                  onPressed: () {
                    AppHaptics.tap();
                    _makePhoneCall(opportunity['Phone1']);
                  },
                ),
                IconButton(
                  tooltip: 'واتساب',
                  icon: const FaIcon(FontAwesomeIcons.whatsapp,
                      size: 19, color: AppColors.whatsapp),
                  onPressed: () {
                    AppHaptics.tap();
                    _openWhatsApp(opportunity['Phone1']);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSwipeBackground(
      Color color, dynamic icon, String label, Alignment alignment) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (alignment == Alignment.centerLeft) ...[
            Text(label,
                style: TextStyle(color: color, fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
          ],
          compatIcon(icon, color: color, size: 24),
          if (alignment == Alignment.centerRight) ...[
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(color: color, fontWeight: FontWeight.bold)),
          ],
        ],
      ),
    );
  }

  void _clearAllFilters() {
    AppHaptics.selection();
    _searchController.clear();
    setState(() {
      searchQuery = '';
      selectedStageId = null;
      selectedSourceId = null;
      selectedAdTypeId = null;
      selectedEmployeeId = null;
      selectedFollowUpStatus = null;
      sortBy = null;
      dateFrom = null;
      dateTo = null;
    });
    _fetchOpportunities();
    _fetchSummary();
  }

  Widget _buildEmptyState() {
    if (_loadError) {
      return AppEmpty(
        message: 'تعذر تحميل الفرص',
        hint: 'تحقق من الاتصال وحاول مرة أخرى',
        icon: Icons.cloud_off_rounded,
        onRefresh: () {
          AppHaptics.tap();
          _loadData();
        },
        refreshLabel: 'إعادة المحاولة',
      );
    }
    if (_activeFiltersCount > 0) {
      return AppEmpty(
        message: 'لا توجد فرص مطابقة',
        hint: 'جرّب تعديل البحث أو مسح الفلاتر',
        icon: Icons.search_off_rounded,
        onRefresh: _clearAllFilters,
        refreshLabel: 'مسح الفلاتر',
      );
    }
    return AppEmpty(
      message: 'لا توجد فرص',
      hint: 'أضف فرصة جديدة للبدء',
      icon: Icons.folder_open_rounded,
      onRefresh: _addNewOpportunity,
      refreshLabel: 'إضافة فرصة',
    );
  }

  Widget _buildFAB() {
    return FloatingActionButton.extended(
      onPressed: () {
        AppHaptics.tap();
        _addNewOpportunity();
      },
      backgroundColor: AppColors.gold,
      foregroundColor: AppColors.navy,
      icon: const FaFaIcon(FontAwesomeIcons.plus, color: AppColors.navy, size: 18),
      label: Text(
        'فرصة جديدة',
        style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold),
      ),
    ).animate().scale(delay: 500.ms, duration: 300.ms);
  }

  void _showSortBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                FaFaIcon(FontAwesomeIcons.arrowDownWideShort,
                    color: AppColors.classicGold(
                        Theme.of(context).brightness == Brightness.dark),
                    size: 18),
                const SizedBox(width: 10),
                Text(
                  'ترتيب حسب',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSortOption('newest', 'الأحدث أولاً', FontAwesomeIcons.arrowDown),
            _buildSortOption('oldest', 'الأقدم أولاً', FontAwesomeIcons.arrowUp),
            _buildSortOption('value_high', 'القيمة (الأعلى)', FontAwesomeIcons.arrowUp),
            _buildSortOption('value_low', 'القيمة (الأقل)', FontAwesomeIcons.arrowDown),
            _buildSortOption('name', 'الاسم (أ → ي)', FontAwesomeIcons.arrowDownAZ),
            _buildSortOption('stage', 'حسب المرحلة', FontAwesomeIcons.stairs),
            const SizedBox(height: 10),
            if (sortBy != null)
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () {
                    AppHaptics.selection();
                    setState(() => sortBy = null);
                    Navigator.pop(context);
                    _fetchOpportunities();
                  },
                  icon: FaFaIcon(FontAwesomeIcons.rotateLeft,
                      size: 14,
                      color: AppColors.classicText2(
                          Theme.of(context).brightness == Brightness.dark)),
                  label: Text('إزالة الترتيب',
                      style: TextStyle(
                          color: AppColors.classicText2(
                              Theme.of(context).brightness ==
                                  Brightness.dark))),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSortOption(String value, String label, dynamic icon) {
    final isSelected = sortBy == value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      leading: compatIcon(icon,
          color: isSelected
              ? AppColors.classicGold(isDark)
              : AppColors.classicText2(isDark),
          size: 16),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isSelected
              ? AppColors.classicGold(isDark)
              : Theme.of(context).colorScheme.onSurface,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      trailing: isSelected
          ? FaFaIcon(FontAwesomeIcons.check,
              color: AppColors.classicGold(isDark), size: 16)
          : null,
      onTap: () {
        AppHaptics.selection();
        setState(() => sortBy = value);
        Navigator.pop(context);
        _fetchOpportunities();
      },
      shape: RoundedRectangleBorder(borderRadius: AppRadius.all(AppRadius.sm)),
      tileColor: isSelected ? AppColors.gold.withValues(alpha: 0.1) : null,
    );
  }

  // ✅ الفلتر المتقدم مع التاريخ
  // ورقة اختيار بقائمة وبحث لحظي (موظف/حملة/مصدر)
  Future<int?> _pickWithSearch({
    required String title,
    required List<dynamic> items,
    required String idKey,
    required String Function(dynamic) labelOf,
    required int? current,
    Widget Function(dynamic)? leadingOf,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    var query = '';
    return showModalBottomSheet<int?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF172B49) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final filtered = items.where((e) {
            final label = labelOf(e).toLowerCase();
            return query.isEmpty || label.contains(query.toLowerCase());
          }).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                left: 18,
                right: 18,
                top: 14,
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 18,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color:
                            Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(title,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.classicText(isDark))),
                  const SizedBox(height: 12),
                  TextField(
                    autofocus: false,
                    style:
                        TextStyle(color: AppColors.classicText(isDark)),
                    decoration: InputDecoration(
                      hintText: 'ابحث...',
                      hintStyle:
                          TextStyle(color: AppColors.classicText2(isDark)),
                      prefixIcon: Icon(Icons.search_rounded,
                          color: isDark
                              ? AppColors.goldLight
                              : AppColors.goldDark),
                      filled: true,
                      fillColor:
                          isDark ? const Color(0xFF0B192B) : const Color(0xFFF7F1E5),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                    ),
                    onChanged: (v) => setSheetState(() => query = v),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight:
                            MediaQuery.of(sheetContext).size.height * 0.45),
                    child: filtered.isEmpty && query.isNotEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 26),
                            child: Center(
                              child: Text('لا توجد نتائج مطابقة',
                                  style: TextStyle(
                                      color:
                                          AppColors.classicText2(isDark))),
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            children: [
                              ListTile(
                                leading: Icon(Icons.all_inclusive_rounded,
                                    color: isDark
                                        ? AppColors.goldLight
                                        : AppColors.goldDark),
                                title: Text('الكل',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color:
                                            AppColors.classicText(isDark))),
                                trailing: current == null
                                    ? const Icon(Icons.check_rounded,
                                        color: AppColors.gold)
                                    : null,
                                onTap: () {
                                  AppHaptics.selection();
                                  Navigator.pop(sheetContext, -1);
                                },
                              ),
                              ...filtered.map((e) {
                                final id = e[idKey] as int?;
                                final selected = id == current;
                                return ListTile(
                                  leading: leadingOf?.call(e),
                                  title: Text(labelOf(e),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontWeight: selected
                                              ? FontWeight.w900
                                              : FontWeight.w600,
                                          color: AppColors.classicText(
                                              isDark))),
                                  trailing: selected
                                      ? const Icon(Icons.check_rounded,
                                          color: AppColors.gold)
                                      : null,
                                  tileColor: selected
                                      ? AppColors.gold
                                          .withValues(alpha: 0.12)
                                      : null,
                                  shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(12)),
                                  onTap: () {
                                    AppHaptics.selection();
                                    Navigator.pop(sheetContext, id);
                                  },
                                );
                              }),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showFilterBottomSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF0B192B) : const Color(0xFFF7F1E5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          Widget section({
            required IconData icon,
            required String title,
            required Widget child,
          }) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF172B49) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.55)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon,
                          size: 18,
                          color: isDark
                              ? AppColors.goldLight
                              : AppColors.goldDark),
                      const SizedBox(width: 8),
                      Text(title,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: AppColors.classicText(isDark))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  child,
                ],
              ),
            );
          }

          Widget pickerField({
            required String hint,
            required String value,
            required VoidCallback onTap,
            VoidCallback? onClear,
          }) {
            return Material(
              color: isDark ? const Color(0xFF0B192B) : const Color(0xFFF7F1E5),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: value.isNotEmpty
                            ? AppColors.gold.withValues(alpha: 0.6)
                            : Theme.of(context)
                                .colorScheme
                                .outlineVariant
                                .withValues(alpha: 0.6)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          value.isEmpty ? hint : value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: value.isEmpty
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                              color: value.isEmpty
                                  ? AppColors.classicText2(isDark)
                                  : AppColors.classicText(isDark)),
                        ),
                      ),
                      if (onClear != null)
                        InkWell(
                          onTap: onClear,
                          child: Icon(Icons.close_rounded,
                              size: 18,
                              color: AppColors.classicText2(isDark)),
                        )
                      else
                        Icon(Icons.keyboard_arrow_down_rounded,
                            color: AppColors.classicText2(isDark)),
                    ],
                  ),
                ),
              ),
            );
          }

          String nameOf(
              List<dynamic> list, String idKey, int? id, String nameKey) {
            if (id == null) return '';
            final found = list.firstWhere((e) => e[idKey] == id,
                orElse: () => <String, dynamic>{});
            return _txt(found[nameKey]);
          }

          Widget dateField(bool isFrom) {
            final date = isFrom ? dateFrom : dateTo;
            return Expanded(
              child: pickerField(
                hint: isFrom ? 'من تاريخ' : 'إلى تاريخ',
                value: date == null
                    ? ''
                    : _arabicDateTime(date.toIso8601String()),
                onTap: () => _selectDate(context, isFrom, setModalState),
                onClear: date == null
                    ? null
                    : () => setModalState(
                        () => isFrom ? dateFrom = null : dateTo = null),
              ),
            );
          }

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Icon(Icons.tune_rounded,
                                color: isDark
                                    ? AppColors.goldLight
                                    : AppColors.goldDark),
                            const SizedBox(width: 9),
                            Text('فلترة الفرص',
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.classicText(isDark))),
                            if (_activeFiltersCount > 0) ...[
                              const SizedBox(width: 9),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.gold
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                      color: AppColors.gold
                                          .withValues(alpha: 0.55)),
                                ),
                                child: Text('$_activeFiltersCount مختارة',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: isDark
                                            ? AppColors.goldLight
                                            : AppColors.goldDark)),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 16),
                        section(
                          icon: Icons.calendar_month_rounded,
                          title: 'الفترة الزمنية',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  dateField(true),
                                  const SizedBox(width: 10),
                                  dateField(false),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _buildDateQuickChip('اليوم', () {
                                      setModalState(() {
                                        dateFrom = DateTime.now();
                                        dateTo = DateTime.now();
                                      });
                                    }),
                                    _buildDateQuickChip('آخر 7 أيام', () {
                                      setModalState(() {
                                        dateTo = DateTime.now();
                                        dateFrom = DateTime.now().subtract(
                                            const Duration(days: 7));
                                      });
                                    }),
                                    _buildDateQuickChip('آخر 30 يوم', () {
                                      setModalState(() {
                                        dateTo = DateTime.now();
                                        dateFrom = DateTime.now().subtract(
                                            const Duration(days: 30));
                                      });
                                    }),
                                    _buildDateQuickChip('هذا الشهر', () {
                                      setModalState(() {
                                        dateFrom = DateTime(DateTime.now().year,
                                            DateTime.now().month, 1);
                                        dateTo = DateTime.now();
                                      });
                                    }),
                                    _buildDateQuickChip('الشهر الماضي', () {
                                      setModalState(() {
                                        dateFrom = DateTime(DateTime.now().year,
                                            DateTime.now().month - 1, 1);
                                        dateTo = DateTime(DateTime.now().year,
                                            DateTime.now().month, 0);
                                      });
                                    }),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        section(
                          icon: Icons.person_rounded,
                          title: 'الموظف المسؤول',
                          child: pickerField(
                            hint: 'اختر الموظف',
                            value: nameOf(employees, 'EmployeeID',
                                selectedEmployeeId, 'FullName'),
                            onClear: selectedEmployeeId == null
                                ? null
                                : () => setModalState(
                                    () => selectedEmployeeId = null),
                            onTap: () async {
                              final picked = await _pickWithSearch(
                                title: 'الموظف المسؤول',
                                items: employees,
                                idKey: 'EmployeeID',
                                labelOf: (e) => _txt(e['FullName']),
                                current: selectedEmployeeId,
                              );
                              if (picked != null) {
                                setModalState(() => selectedEmployeeId =
                                    picked == -1 ? null : picked);
                              }
                            },
                          ),
                        ),
                        section(
                          icon: Icons.campaign_rounded,
                          title: 'الحملة الإعلانية',
                          child: pickerField(
                            hint: 'اختر الحملة',
                            value: nameOf(adTypes, 'AdTypeID',
                                selectedAdTypeId, 'AdTypeName'),
                            onClear: selectedAdTypeId == null
                                ? null
                                : () => setModalState(
                                    () => selectedAdTypeId = null),
                            onTap: () async {
                              final picked = await _pickWithSearch(
                                title: 'الحملة الإعلانية',
                                items: adTypes,
                                idKey: 'AdTypeID',
                                labelOf: (e) => _txt(e['AdTypeName']),
                                current: selectedAdTypeId,
                              );
                              if (picked != null) {
                                setModalState(() => selectedAdTypeId =
                                    picked == -1 ? null : picked);
                              }
                            },
                          ),
                        ),
                        section(
                          icon: Icons.schedule_rounded,
                          title: 'حالة المتابعة',
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildFollowUpChip(
                                  'الكل', null, setModalState),
                              _buildFollowUpChip(
                                  'متأخرة', 'Overdue', setModalState),
                              _buildFollowUpChip(
                                  'اليوم', 'Today', setModalState),
                              _buildFollowUpChip(
                                  'غداً', 'Tomorrow', setModalState),
                              _buildFollowUpChip(
                                  'قادم', 'Upcoming', setModalState),
                            ],
                          ),
                        ),
                        section(
                          icon: Icons.share_rounded,
                          title: 'المصدر',
                          child: pickerField(
                            hint: 'اختر المصدر',
                            value: selectedSourceId == null
                                ? ''
                                : _platformOf(nameOf(sources, 'SourceID',
                                            selectedSourceId, 'SourceName')
                                        .isNotEmpty
                                    ? nameOf(sources, 'SourceID',
                                        selectedSourceId, 'SourceName')
                                    : nameOf(sources, 'SourceID',
                                        selectedSourceId, 'SourceNameAr'))
                                    .label,
                            onClear: selectedSourceId == null
                                ? null
                                : () => setModalState(
                                    () => selectedSourceId = null),
                            onTap: () async {
                              final picked = await _pickWithSearch(
                                title: 'المصدر',
                                items: sources,
                                idKey: 'SourceID',
                                labelOf: (e) => _platformOf(_txt(
                                        e['SourceName'] ?? e['SourceNameAr']))
                                    .label,
                                current: selectedSourceId,
                                leadingOf: (e) => _platformIcon(
                                    _platformOf(_txt(
                                        e['SourceName'] ?? e['SourceNameAr'])),
                                    18,
                                    isDark),
                              );
                              if (picked != null) {
                                setModalState(() => selectedSourceId =
                                    picked == -1 ? null : picked);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                      18,
                      10,
                      18,
                      MediaQuery.of(context).viewInsets.bottom + 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            AppHaptics.selection();
                            setModalState(() {
                              selectedFollowUpStatus = null;
                              selectedSourceId = null;
                              selectedAdTypeId = null;
                              selectedEmployeeId = null;
                              dateFrom = null;
                              dateTo = null;
                            });
                            setState(() {
                              selectedFollowUpStatus = null;
                              selectedSourceId = null;
                              selectedStageId = null;
                              selectedAdTypeId = null;
                              selectedEmployeeId = null;
                              dateFrom = null;
                              dateTo = null;
                              sortBy = null;
                            });
                            Navigator.pop(context);
                            _fetchOpportunities();
                            _fetchSummary();
                          },
                          icon: const Icon(Icons.restart_alt_rounded,
                              size: 18),
                          label: const FittedBox(
                              fit: BoxFit.scaleDown, child: Text('مسح الكل')),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.classicText(isDark),
                            side: BorderSide(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant),
                            padding:
                                const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: () {
                            AppHaptics.tap();
                            Navigator.pop(context);
                            setState(() {});
                            _fetchOpportunities();
                            _fetchSummary();
                          },
                          icon: const Icon(Icons.check_rounded, size: 19),
                          label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('تطبيق الفلاتر')),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.navy,
                            foregroundColor: const Color(0xFFF1EDE2),
                            side: BorderSide(
                                color:
                                    AppColors.gold.withValues(alpha: 0.55)),
                            padding:
                                const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            textStyle: const TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildDateQuickChip(String label, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Material(
        color: AppColors.gold.withValues(alpha: isDark ? 0.16 : 0.13),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: () {
            AppHaptics.selection();
            onTap();
          },
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border:
                  Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? AppColors.goldLight : AppColors.goldDark)),
          ),
        ),
      ),
    );
  }

  Widget _buildFollowUpChip(
      String label, String? value, StateSetter setModalState) {
    final isSelected = selectedFollowUpStatus == value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isSelected
          ? AppColors.navy
          : (isDark ? const Color(0xFF0B192B) : const Color(0xFFF7F1E5)),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: () {
          AppHaptics.selection();
          setModalState(
              () => selectedFollowUpStatus = isSelected ? null : value);
        },
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
                color: isSelected
                    ? AppColors.gold
                    : Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isSelected) ...[
                const Icon(Icons.check_rounded,
                    size: 14, color: AppColors.goldLight),
                const SizedBox(width: 5),
              ],
              Text(label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: isSelected
                          ? const Color(0xFFF1EDE2)
                          : AppColors.classicText(isDark))),
            ],
          ),
        ),
      ),
    );
  }

  void _openOpportunityDetails(dynamic opportunity) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OpportunityDetailsScreen(
          opportunity: opportunity,
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    ).then((_) {
      _loadData();
    });
  }

  /// تسجيل تواصل سريع على فرصة الكارت — الأكشن الوحيد الذي كانت
  /// تضيفه stage_clients_screen المحذوفة فوق فلتر المرحلة الموجود
  /// هنا أصلًا ببلاطات المراحل وباقي الفلاتر.
  void _openAddInteraction(dynamic opportunity) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddOpportunityScreen(
          userId: widget.userId,
          username: widget.username,
          preSelectedPartyId:
              opportunity['PartyID'] ?? opportunity['PartyId'],
          preSelectedOpportunityId:
              opportunity['OpportunityID'] ?? opportunity['OpportunityId'],
          lockPreSelection: true,
        ),
      ),
    );
    if (result == true) {
      _loadData();
    }
  }

  void _addNewOpportunity() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddOpportunityScreen(
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );

    if (result == true) {
      _loadData();
    }
  }
}