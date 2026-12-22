import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../features/home/widgets/staggered_reveal.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/design_tokens.dart';
import '../services/permission_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/design_kit.dart';
import 'add_client_screen.dart';
import 'client_card_screen.dart';

/// قائمة العملاء — بنفس بنية «العملاء المحتملين» و«متابعة الفرص»
/// المعتمدة: هيدر كحلي مدمج ببلاطات إحصائية (هي نفسها فلتر
/// الفترة)، بحث حبة بيضاء وزرا فلاتر/ترتيب بجواره، طرق عرض
/// كروت/شبكة/مضغوط محفوظة، وكارت أبيض منظم بكل البيانات
/// الحقيقية في شبكة موسومة عمودين والفارغ مخفي. لا خط مفروض
/// أبدًا — خط إعدادات أحمد وحجمه يمشيان في كل نص.
class ClientsScreen extends StatefulWidget {
  final int userId;
  final String username;

  const ClientsScreen({Key? key, required this.userId, required this.username})
    : super(key: key);

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  List<dynamic> clients = [];
  List<dynamic> filteredClients = [];
  Map<String, dynamic> summary = {};
  bool loading = true;
  String? errorMessage;

  // ✅ متغيرات الـ Pagination
  int currentPage = 1;
  int pageSize = 20;
  bool hasMoreData = true;
  bool loadingMore = false;
  final ScrollController _scrollController = ScrollController();

  final TextEditingController _searchController = TextEditingController();
  bool _exporting = false;
  String searchQuery = '';
  String selectedFilter = 'all';
  String sortBy = 'newest';

  // طريقة العرض: cards | grid | compact — اختيار محفوظ
  String _viewMode = 'cards';
  static const _viewModeKey = 'clients_view_mode';

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  bool get _hasActiveFilters =>
      selectedFilter != 'all' || searchQuery.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadViewMode();
    fetchSummary();
    fetchClients();

    // ✅ listener للتحميل التلقائي عند الوصول لنهاية القائمة
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose(); // ✅ مهم: تنظيف الـ ScrollController
    super.dispose();
  }

  Future<void> _loadViewMode() async {
    final prefs = await SharedPreferences.getInstance();
    final vm = prefs.getString(_viewModeKey);
    if (vm != null && ['cards', 'grid', 'compact'].contains(vm) && mounted) {
      setState(() => _viewMode = vm);
    }
  }

  Future<void> _setViewMode(String mode) async {
    AppHaptics.selection();
    setState(() => _viewMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_viewModeKey, mode);
  }

  // ✅ دالة جديدة: تتحقق لو المستخدم وصل لنهاية القائمة
  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      // وصلنا قرب النهاية بـ 200 pixel
      if (!loadingMore && hasMoreData && searchQuery.isEmpty) {
        loadMoreClients();
      }
    }
  }

  Future<void> fetchSummary() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/clients/summary'),
        headers: SessionService.instance.authHeaders,
      );

      // طباعة للتشخيص - سأزيلها لاحقًا
      print('📊 إحصائيات - كود الاستجابة: ${res.statusCode}');
      print('📊 إحصائيات - نص الاستجابة: ${res.body}');

      if (res.statusCode == 200) {
        setState(() => summary = jsonDecode(res.body));
      } else {
        print('⚠️ الخادم رجع كود خطأ: ${res.statusCode}');
        // تعيين قيم افتراضية إذا فشل الاتصال
        setState(() {
          summary = {'totalClients': 0, 'newToday': 0, 'newThisMonth': 0};
        });
      }
    } catch (e) {
      print('❌ خطأ في جلب الإحصائيات: $e');
      // تعيين قيم افتراضية في حالة الخطأ
      setState(() {
        summary = {'totalClients': 0, 'newToday': 0, 'newThisMonth': 0};
      });
    }
  }

  // ✅ الكود الجديد - Error Handling صحيح
  Future<void> fetchClients({bool refresh = false}) async {
    if (refresh) {
      setState(() {
        currentPage = 1;
        hasMoreData = true;
        clients = [];
        filteredClients = [];
      });
    }

    setState(() {
      loading = true;
      errorMessage = null;
    });

    try {
      final res = await http
          .get(
            Uri.parse(
              '$baseUrl/api/clients?page=$currentPage&pageSize=$pageSize',
            ),
            headers: SessionService.instance.authHeaders,
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);

        // التحقق من نوع البيانات
        List<dynamic> newClients;
        if (data is List) {
          newClients = data;
        } else if (data is Map && data['data'] != null) {
          newClients = data['data'];
        } else {
          newClients = [];
        }

        setState(() {
          clients = newClients;
          filteredClients = newClients;
          loading = false;
          hasMoreData = newClients.length >= pageSize;
        });
      } else {
        setState(() {
          loading = false;
          errorMessage = 'خطأ من السيرفر: ${res.statusCode}';
        });
      }
    } on FormatException catch (e) {
      setState(() {
        loading = false;
        errorMessage = 'خطأ في البيانات من السيرفر';
      });
      print('❌ JSON Error: $e');
    } catch (e) {
      setState(() {
        loading = false;
        errorMessage = 'فشل في تحميل العملاء. تأكد من اتصالك بالإنترنت';
      });
      print('❌ Error: $e');
    }
  }

  Future<void> loadMoreClients() async {
    if (loadingMore || !hasMoreData) return;

    setState(() {
      loadingMore = true;
    });

    try {
      final nextPage = currentPage + 1;
      final res = await http
          .get(
            Uri.parse('$baseUrl/api/clients?page=$nextPage&pageSize=$pageSize'),
            headers: SessionService.instance.authHeaders,
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);

        List<dynamic> newClients;
        if (data is List) {
          newClients = data;
        } else if (data is Map && data['data'] != null) {
          newClients = data['data'];
        } else {
          newClients = [];
        }

        setState(() {
          currentPage = nextPage;
          clients.addAll(newClients);
          filteredClients = clients;
          loadingMore = false;
          hasMoreData = newClients.length >= pageSize;
        });
      } else {
        setState(() {
          loadingMore = false;
        });
      }
    } catch (e) {
      setState(() {
        loadingMore = false;
      });
      print('❌ Load More Error: $e');
    }
  }

  void _filterClients(String query) {
    setState(() {
      searchQuery = query;

      // الخطوة 1: فلترة حسب التصنيف
      List<dynamic> result = List.from(clients);

      if (selectedFilter == 'today') {
        final today = DateTime.now();
        result = clients.where((client) {
          // ✅ تغيير من CreatedDate إلى CreatedAt
          final dateStr = client['CreatedAt']?.toString() ?? '';
          if (dateStr.isEmpty) return false;
          try {
            final date = DateTime.parse(dateStr);
            return date.year == today.year &&
                date.month == today.month &&
                date.day == today.day;
          } catch (e) {
            print('❌ Error parsing date: $dateStr');
            return false;
          }
        }).toList();
      } else if (selectedFilter == 'month') {
        final now = DateTime.now();
        result = clients.where((client) {
          // ✅ تغيير من CreatedDate إلى CreatedAt
          final dateStr = client['CreatedAt']?.toString() ?? '';
          if (dateStr.isEmpty) return false;
          try {
            final date = DateTime.parse(dateStr);
            return date.year == now.year && date.month == now.month;
          } catch (e) {
            print('❌ Error parsing date: $dateStr');
            return false;
          }
        }).toList();
      }

      // الخطوة 2: فلترة حسب البحث
      if (query.isNotEmpty) {
        final searchLower = query.toLowerCase();
        result = result.where((client) {
          final name = client['PartyName']?.toString().toLowerCase() ?? '';
          final phone = client['Phone']?.toString().toLowerCase() ?? '';
          final phone2 = client['Phone2']?.toString().toLowerCase() ?? '';
          final nationalId =
              client['NationalID']?.toString().toLowerCase() ?? '';
          return name.contains(searchLower) ||
              phone.contains(searchLower) ||
              phone2.contains(searchLower) ||
              nationalId.contains(searchLower);
        }).toList();
      }

      filteredClients = result;
    });
  }

  void _sortClients() {
    setState(() {
      switch (sortBy) {
        case 'newest':
          filteredClients.sort((a, b) {
            final dateA = a['CreatedDate']?.toString() ?? '';
            final dateB = b['CreatedDate']?.toString() ?? '';
            return dateB.compareTo(dateA); // الأحدث أولاً
          });
          break;
        case 'oldest':
          filteredClients.sort((a, b) {
            final dateA = a['CreatedDate']?.toString() ?? '';
            final dateB = b['CreatedDate']?.toString() ?? '';
            return dateA.compareTo(dateB); // الأقدم أولاً
          });
          break;
        case 'nameAZ':
          filteredClients.sort((a, b) {
            final nameA = a['PartyName']?.toString() ?? '';
            final nameB = b['PartyName']?.toString() ?? '';
            return nameA.compareTo(nameB); // أ - ي
          });
          break;
        case 'nameZA':
          filteredClients.sort((a, b) {
            final nameA = a['PartyName']?.toString() ?? '';
            final nameB = b['PartyName']?.toString() ?? '';
            return nameB.compareTo(nameA); // ي - أ
          });
          break;
      }
    });
  }

  void _applyFilter(String value) {
    AppHaptics.selection();
    setState(() => selectedFilter = value);
    _filterClients(searchQuery);
  }

  void _clearFilters() {
    AppHaptics.selection();
    _searchController.clear();
    setState(() => selectedFilter = 'all');
    _filterClients('');
  }

  Future<void> _refreshAll() async {
    await fetchSummary();
    await fetchClients(refresh: true);
  }

  // تصدير العملاء — مرآة زر «تصدير Excel» في بلازور: الملف
  // يُبنى في الخادم (GET /api/clients/export) بنفس الأعمدة
  // والفلاتر الظاهرة هنا (بحث + رقاقة الفترة + ترتيب)،
  // والبوابة عرض قائمة الأطراف كما في صفحة بلازور.
  bool get _canExportClients {
    final permissions = PermissionService();
    return permissions.isAdmin || permissions.canView(FormNames.partiesList);
  }

  Future<void> _exportClients() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final now = DateTime.now();
      String dateOnly(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
      final params = <String, String>{
        'partyType': '1',
        'isActive': 'true',
        if (searchQuery.trim().isNotEmpty) 'search': searchQuery.trim(),
        'sortBy': sortBy.startsWith('name') ? 'PartyName' : 'CreatedAt',
        'sortDescending': (sortBy == 'newest' || sortBy == 'nameZA')
            ? 'true'
            : 'false',
        if (selectedFilter == 'today') ...{
          'createdFrom': dateOnly(now),
          'createdTo': dateOnly(now),
        },
        if (selectedFilter == 'month') ...{
          'createdFrom': dateOnly(DateTime(now.year, now.month, 1)),
          'createdTo': dateOnly(now),
        },
      };
      final uri = Uri.parse('$baseUrl/api/clients/export')
          .replace(queryParameters: params);
      final res = await http
          .get(
            uri,
            headers: {
              ...SessionService.instance.authHeaders,
              'Accept': 'text/csv',
            },
          )
          .timeout(const Duration(seconds: 60));

      if (res.statusCode == 403) {
        _showErrorSnackBar('غير مصرح لك بتصدير العملاء');
        return;
      }
      if (res.statusCode != 200) {
        _showErrorSnackBar('حدث خطأ في التصدير');
        return;
      }

      // اسم الملف من الخادم (Customers_yyyyMMdd_HHmmss.csv)
      var fileName = 'Customers.csv';
      final disposition = res.headers['content-disposition'] ?? '';
      final match = RegExp(r'filename="?([^";]+)"?').firstMatch(disposition);
      if (match != null) fileName = match.group(1)!;

      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/$fileName');
      await file.writeAsBytes(res.bodyBytes, flush: true);

      if (!mounted) return;
      final count = res.headers['x-export-count'];
      AppSnackbar.show(
        context,
        count != null ? 'تم تصدير $count سجل بنجاح' : 'تم التصدير بنجاح',
        type: AppSnackType.success,
        duration: const Duration(seconds: 2),
      );
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: 'text/csv')],
          text: 'تصدير العملاء',
        ),
      );
    } catch (e) {
      if (mounted) _showErrorSnackBar('حدث خطأ في التصدير');
      print('❌ Export Error: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showErrorSnackBar(String message) {
    AppSnackbar.show(context, message, type: AppSnackType.error);
  }

  // ✅ دالة الاتصال
  Future<void> _makePhoneCall(String phoneNumber) async {
    // تنظيف الرقم من أي مسافات أو رموز
    final cleanNumber = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    final Uri uri = Uri(scheme: 'tel', path: cleanNumber);

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        _showErrorSnackBar('لا يمكن إجراء المكالمة');
      }
    } catch (e) {
      _showErrorSnackBar('حدث خطأ أثناء الاتصال');
    }
  }

  // ✅ دالة الواتساب
  Future<void> _openWhatsApp(String phoneNumber) async {
    // تنظيف الرقم وإضافة كود مصر لو مش موجود
    String cleanNumber = phoneNumber.replaceAll(RegExp(r'[^\d]'), '');

    // لو الرقم بيبدأ بـ 0، نشيله ونضيف 20
    if (cleanNumber.startsWith('0')) {
      cleanNumber = '2$cleanNumber';
    }
    // لو الرقم مش بيبدأ بـ 20، نضيف 20
    if (!cleanNumber.startsWith('20')) {
      cleanNumber = '20$cleanNumber';
    }

    final Uri uri = Uri.parse('https://wa.me/$cleanNumber');

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        _showErrorSnackBar('لا يمكن فتح الواتساب');
      }
    } catch (e) {
      _showErrorSnackBar('حدث خطأ أثناء فتح الواتساب');
    }
  }

  // ✅ دالة نسخ الرقم
  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    AppSnackbar.show(
      context,
      'تم نسخ: $text',
      type: AppSnackType.success,
      duration: const Duration(seconds: 2),
    );
  }

  void _openAddClient() {
    AppHaptics.tap();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddClientScreen(username: widget.username),
      ),
    ).then((result) {
      if (result == true) _refreshAll();
    });
  }

  void _openEditClient(Map<String, dynamic> client) {
    AppHaptics.tap();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            AddClientScreen(username: widget.username, existingClient: client),
      ),
    ).then((result) {
      if (result == true) _refreshAll();
    });
  }

  /// بطاقة العميل الكاملة (ملف العميل وفرصته المفتوحة وسجل
  /// تواصله) بالعميل المحدد. ورقة «تفاصيل سريعة» الداخلية باقية
  /// من الضغط المطوّل لأن فيها إجراء «تعديل» غير الموجود في
  /// البطاقة؛ باقي إجراءات القائمة كما هي حرفيًا.
  void _openClientCard(Map<String, dynamic> client) {
    final partyId = client['PartyID'];
    if (partyId is! int) {
      // بلا رقم عميل صالح لا تفتح البطاقة على عميل خاطئ؛
      // الورقة الداخلية تعرض ما هو معروف من الصف نفسه.
      _showClientDetails(client);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ClientCardScreen(
          userId: widget.userId,
          username: widget.username,
          initialPartyId: partyId,
          initialClient: client,
        ),
      ),
    );
  }

  /// تاريخ الإنشاء بصيغة عربية مقروءة في سطر واحد
  /// (مثال: 21 ديسمبر 2026 • 1:49 ص) بدل الصيغة الخام من الخادم.
  String _fmtDate(dynamic v) {
    if (v == null || '$v'.trim().isEmpty) return '';
    final raw = '$v'.trim();
    DateTime? dt = DateTime.tryParse(raw);
    if (dt == null) {
      for (final pattern in const [
        'M/d/yyyy h:mm:ss a',
        'M/d/yyyy h:mm a',
        'yyyy/MM/dd HH:mm:ss',
        'yyyy/MM/dd HH:mm',
        'd/M/yyyy HH:mm',
        'yyyy-MM-dd',
      ]) {
        try {
          dt = DateFormat(pattern).parseStrict(raw);
          break;
        } catch (_) {}
      }
    }
    if (dt == null) return raw;
    final local = dt.toLocal();
    const months = [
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
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'ص' : 'م';
    return '${local.day} ${months[local.month - 1]} ${local.year} • $hour12:$minute $period';
  }

  String _formatNumber(dynamic number) {
    if (number == null) return '0';
    return number.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
  }

  // ══════════════════════════════════════════════
  // البناء: هيدر كحلي مدمج + بحث/فلاتر + قائمة بثلاث طرق عرض
  // ══════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: 'frm_PartiesList'),
      backgroundColor: AppColors.classicBg(isDark),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _refreshAll,
          color: AppColors.gold,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: StaggeredReveal(index: 0, child: _buildHeader(isDark)),
              ),
              SliverToBoxAdapter(
                child: StaggeredReveal(
                  index: 1,
                  child: _buildFilterSection(isDark),
                ),
              ),
              SliverToBoxAdapter(child: _buildResultsBar(isDark)),
              if (loading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppLoading(),
                )
              else if (errorMessage != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildErrorState(),
                )
              else if (filteredClients.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(),
                )
              else if (_viewMode == 'grid')
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      // يكبر مع مقياس خط الإعدادات حتى لا يفيض المحتوى
                      mainAxisExtent:
                          348 +
                          ((MediaQuery.textScalerOf(context).scale(1) - 1)
                                  .clamp(0.0, 0.5) *
                              220),
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => StaggeredReveal(
                        index: index + 2,
                        child: _buildClientGridCard(
                          filteredClients[index],
                          index,
                          isDark,
                        ),
                      ),
                      childCount: filteredClients.length,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        if (index == filteredClients.length) {
                          return _buildLoadingMoreIndicator(isDark);
                        }
                        return StaggeredReveal(
                          index: index + 2,
                          child: _viewMode == 'compact'
                              ? _buildClientCompactRow(
                                  filteredClients[index],
                                  index,
                                  isDark,
                                )
                              : _buildClientCard(
                                  filteredClients[index],
                                  index,
                                  isDark,
                                ),
                        );
                      },
                      childCount:
                          filteredClients.length + (loadingMore ? 1 : 0),
                    ),
                  ),
                ),
              if (_viewMode == 'grid' && loadingMore)
                SliverToBoxAdapter(child: _buildLoadingMoreIndicator(isDark)),
            ],
          ),
        ),
      ),
      floatingActionButton: _buildFAB(),
    );
  }

  // ── الهيدر الكحلي المدمج: عنوان + إجمالي + بلاطتا فترة ──
  Widget _buildHeader(bool isDark) {
    final topPad = MediaQuery.of(context).padding.top;
    final totalClients = summary['totalClients'] ?? 0;
    final newToday = summary['newToday'] ?? 0;
    final newThisMonth = summary['newThisMonth'] ?? 0;
    return Container(
      padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppDrawerMenuButton(color: Colors.white),
              Expanded(
                child: Column(
                  children: [
                    const Text(
                      'العملاء',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Container(
                      width: 34,
                      height: 3,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'إدارة بيانات العملاء',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
              // تصدير Excel — يظهر لمن له عرض قائمة الأطراف فقط
              if (_canExportClients) ...[
                _headerCircleButton(
                  icon: Icons.file_download_rounded,
                  tooltip: 'تصدير Excel',
                  busy: _exporting,
                  onTap: () {
                    AppHaptics.tap();
                    _exportClients();
                  },
                ),
                const SizedBox(width: 8),
              ],
              _headerCircleButton(
                icon: Icons.refresh_rounded,
                tooltip: 'تحديث',
                busy: loading,
                onTap: () {
                  AppHaptics.tap();
                  _refreshAll();
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          // الإجمالي — قابل للضغط (كل الفترات)
          GestureDetector(
            onTap: () => _applyFilter('all'),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.65),
                      width: 1.4,
                    ),
                    color: AppColors.gold.withValues(alpha: 0.12),
                  ),
                  child: const Icon(
                    Icons.people_alt_rounded,
                    color: AppColors.goldLight,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 1.4,
                  height: 46,
                  color: AppColors.gold.withValues(alpha: 0.55),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'إجمالي العملاء',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          _formatNumber(totalClients),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (selectedFilter == 'all')
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Text(
                      'الكل',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // بلاطتا الفترة — هي فلتر الفترة نفسه، بلا تكرار
          Row(
            children: [
              Expanded(
                child: _buildStatTile(
                  value: 'today',
                  label: 'عملاء اليوم',
                  count: newToday,
                  icon: Icons.person_add_alt_1_rounded,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _buildStatTile(
                  value: 'month',
                  label: 'هذا الشهر',
                  count: newThisMonth,
                  icon: Icons.calendar_month_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerCircleButton({
    required IconData icon,
    required String tooltip,
    bool busy = false,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
            color: Colors.white.withValues(alpha: 0.06),
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(11),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.goldLight,
                  ),
                )
              : Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }

  Widget _buildStatTile({
    required String value,
    required String label,
    required dynamic count,
    required IconData icon,
  }) {
    final isSelected = selectedFilter == value;
    return GestureDetector(
      onTap: () => _applyFilter(isSelected ? 'all' : value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.gold.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? AppColors.gold
                : Colors.white.withValues(alpha: 0.14),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: AppColors.goldLight),
                const SizedBox(width: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.white70,
                        fontSize: 11,
                        fontWeight: isSelected
                            ? FontWeight.w900
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _formatNumber(count),
                style: TextStyle(
                  color: isSelected ? AppColors.goldLight : Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════
  // FILTER SECTION — بحث حبة بيضاء + فلاتر/ترتيب + طريقة العرض
  // ══════════════════════════════════════════════
  Widget _buildFilterSection(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.classicCard(isDark),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.classicBorder(isDark)),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.06),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: _filterClients,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.classicText(isDark),
                    ),
                    decoration: InputDecoration(
                      hintText: 'بحث بالاسم، الهاتف، أو الرقم القومي...',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.classicHint(isDark),
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: AppColors.classicGold(isDark),
                        size: 21,
                      ),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.classicText2(isDark),
                              ),
                              onPressed: () {
                                AppHaptics.selection();
                                _searchController.clear();
                                _filterClients('');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildActionIcon(
                icon: Icons.tune_rounded,
                isDark: isDark,
                badge: selectedFilter != 'all',
                onTap: () {
                  AppHaptics.tap();
                  _showFilterSheet(isDark);
                },
              ),
              const SizedBox(width: 8),
              _buildActionIcon(
                icon: Icons.swap_vert_rounded,
                isDark: isDark,
                onTap: () {
                  AppHaptics.tap();
                  _showSortSheet(isDark);
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'طريقة العرض',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: AppColors.classicText2(isDark),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${filteredClients.length} عميل',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicGold(isDark),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.classicCard(isDark),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _viewToggleBtn(
                      'cards',
                      Icons.view_agenda_rounded,
                      'كروت',
                      isDark,
                    ),
                    _viewToggleBtn(
                      'grid',
                      Icons.grid_view_rounded,
                      'شبكة',
                      isDark,
                    ),
                    _viewToggleBtn(
                      'compact',
                      Icons.view_list_rounded,
                      'مضغوط',
                      isDark,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _viewToggleBtn(String mode, IconData icon, String label, bool isDark) {
    final sel = _viewMode == mode;
    return GestureDetector(
      onTap: () => _setViewMode(mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: sel
              ? (isDark
                    ? AppColors.gold.withValues(alpha: 0.22)
                    : AppColors.navy)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: sel ? AppColors.goldLight : AppColors.classicText2(isDark),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: sel
                    ? (isDark ? AppColors.goldLight : Colors.white)
                    : AppColors.classicText2(isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionIcon({
    required IconData icon,
    required bool isDark,
    bool badge = false,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: badge ? AppColors.gold : AppColors.classicBorder(isDark),
              ),
            ),
            child: Icon(icon, color: AppColors.classicText(isDark), size: 22),
          ),
          if (badge)
            PositionedDirectional(
              top: -4,
              end: -4,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.classicBg(isDark)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── شريط النتائج: شرائح الفلاتر النشطة فقط عند وجودها ──
  Widget _buildResultsBar(bool isDark) {
    if (!_hasActiveFilters) return const SizedBox(height: 4);
    const filterLabels = {'today': 'عملاء اليوم', 'month': 'هذا الشهر'};
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (selectedFilter != 'all')
              _buildActiveFilterChip(
                label: filterLabels[selectedFilter] ?? selectedFilter,
                isDark: isDark,
                onRemove: () => _applyFilter('all'),
              ),
            if (searchQuery.trim().isNotEmpty)
              _buildActiveFilterChip(
                label: '"${searchQuery.trim()}"',
                isDark: isDark,
                onRemove: () {
                  _searchController.clear();
                  _filterClients('');
                },
              ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: _clearFilters,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.classicError(isDark)
                      .withValues(alpha: isDark ? 0.18 : 0.08),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: AppColors.classicError(isDark)
                        .withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.restart_alt_rounded,
                      size: 13,
                      color: AppColors.classicError(isDark),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'مسح الكل',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.classicError(isDark),
                      ),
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

  Widget _buildActiveFilterChip({
    required String label,
    required bool isDark,
    required VoidCallback onRemove,
  }) {
    final ink = AppColors.classicGold(isDark);
    return Container(
      margin: const EdgeInsetsDirectional.only(end: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: ink.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () {
              AppHaptics.selection();
              onRemove();
            },
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.close_rounded, size: 10, color: ink),
            ),
          ),
        ],
      ),
    );
  }

  // ── ورقة اختيار قابلة للبحث (فلاتر الفترة / الترتيب) ──
  void _showPickSheet({
    required bool isDark,
    required String title,
    required List<(String, String, IconData)> options,
    required String current,
    required ValueChanged<String> onSelected,
  }) {
    final searchCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = searchCtrl.text.trim();
          final visible = q.isEmpty
              ? options
              : options.where((o) => o.$2.contains(q)).toList();
          return Container(
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              20 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.classicBorder(isDark),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AppColors.classicText(isDark),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.classicInner(isDark),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.classicBorder(isDark)),
                  ),
                  child: TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setSheetState(() {}),
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.classicText(isDark),
                    ),
                    decoration: InputDecoration(
                      hintText: 'ابحث في الخيارات...',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.classicHint(isDark),
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: AppColors.classicGold(isDark),
                        size: 20,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'لا توجد خيارات مطابقة',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.classicHint(isDark),
                      ),
                    ),
                  )
                else
                  ...visible.map((option) {
                    final (value, label, icon) = option;
                    final selected = current == value;
                    return ListTile(
                      leading: Icon(
                        icon,
                        color: selected
                            ? AppColors.classicGold(isDark)
                            : AppColors.classicText2(isDark),
                        size: 20,
                      ),
                      title: Text(
                        label,
                        style: TextStyle(
                          fontWeight: selected
                              ? FontWeight.w900
                              : FontWeight.w600,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                      trailing: selected
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.classicGold(isDark),
                              size: 20,
                            )
                          : null,
                      onTap: () {
                        Navigator.pop(ctx);
                        onSelected(value);
                      },
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                    );
                  }),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    ).whenComplete(searchCtrl.dispose);
  }

  void _showFilterSheet(bool isDark) {
    _showPickSheet(
      isDark: isDark,
      title: 'فلترة حسب الفترة',
      options: const [
        ('all', 'الكل', Icons.people_alt_rounded),
        ('today', 'اليوم', Icons.today_rounded),
        ('month', 'هذا الشهر', Icons.calendar_month_rounded),
      ],
      current: selectedFilter,
      onSelected: _applyFilter,
    );
  }

  void _showSortSheet(bool isDark) {
    _showPickSheet(
      isDark: isDark,
      title: 'ترتيب حسب',
      options: const [
        ('newest', 'الأحدث أولاً', Icons.arrow_downward_rounded),
        ('oldest', 'الأقدم أولاً', Icons.arrow_upward_rounded),
        ('nameAZ', 'الاسم (أ - ي)', Icons.sort_by_alpha_rounded),
        ('nameZA', 'الاسم (ي - أ)', Icons.sort_by_alpha_rounded),
      ],
      current: sortBy,
      onSelected: (value) {
        AppHaptics.selection();
        setState(() => sortBy = value);
        _filterClients(searchQuery);
        _sortClients();
      },
    );
  }

  Widget _buildEmptyState() {
    if (_hasActiveFilters) {
      return AppEmpty(
        icon: Icons.search_off_rounded,
        message: 'لا توجد نتائج مطابقة',
        hint: 'جرّب تغيير كلمات البحث أو إعادة تعيين الفلاتر.',
        onRefresh: _clearFilters,
        refreshLabel: 'مسح الفلاتر',
      );
    }
    return AppEmpty(
      icon: Icons.people_outline_rounded,
      message: 'لا يوجد عملاء',
      hint: 'اضغط + لإضافة عميل جديد',
      onRefresh: _refreshAll,
      refreshLabel: 'إعادة المحاولة',
    );
  }

  Widget _buildErrorState() {
    return AppError(message: errorMessage!, onRetry: _refreshAll);
  }

  Widget _buildLoadingMoreIndicator(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      alignment: Alignment.center,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              color: AppColors.gold,
              strokeWidth: 2,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Text(
            'جاري تحميل المزيد...',
            style: TextStyle(
              color: AppColors.classicText2(isDark),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════
  // CLIENT CARD — كارت منظم: شبكة موسومة + إجراءات مسمّاة
  // ══════════════════════════════════════════════

  String _v(Map<String, dynamic> client, String key) =>
      '${client[key] ?? ''}'.trim();

  /// خلايا شبكة المعلومات بكل الحقول الحقيقية، والفارغة مخفية.
  /// (الرقم الضريبي TaxNumber محذوف من العرض أصلًا بقرار سابق
  /// في الكود — لا يُعاد، ولا حقل مصدر/منصة للعملاء أصلًا.)
  List<(IconData, String, String, bool)> _clientCells(
    Map<String, dynamic> client,
  ) {
    final phone = _v(client, 'Phone');
    final phone2 = _v(client, 'Phone2');
    return [
      if (phone.isNotEmpty || phone2.isNotEmpty)
        (
          Icons.phone_iphone_rounded,
          'الهاتف',
          [phone, phone2].where((p) => p.isNotEmpty).join('\n'),
          true,
        ),
      if (_v(client, 'Email').isNotEmpty)
        (Icons.alternate_email_rounded, 'البريد', _v(client, 'Email'), true),
      if (_v(client, 'ContactPerson').isNotEmpty)
        (
          Icons.person_outline_rounded,
          'جهة الاتصال',
          _v(client, 'ContactPerson'),
          false,
        ),
      if (_v(client, 'Address').isNotEmpty)
        (Icons.location_on_outlined, 'العنوان', _v(client, 'Address'), false),
      if (_v(client, 'NationalID').isNotEmpty)
        (Icons.badge_outlined, 'الرقم القومي', _v(client, 'NationalID'), true),
      if (_v(client, 'FloorNumber').isNotEmpty)
        (
          Icons.apartment_rounded,
          'رقم الدور',
          _v(client, 'FloorNumber'),
          false,
        ),
      if (_v(client, 'Notes').isNotEmpty)
        (Icons.notes_rounded, 'ملاحظات', _v(client, 'Notes'), false),
    ];
  }

  Widget _avatar(String name, double size, bool isDark) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: isDark
            ? Border.all(color: AppColors.gold.withValues(alpha: 0.45))
            : null,
      ),
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : 'ع',
          style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.w900,
            color: AppColors.goldLight,
          ),
        ),
      ),
    );
  }

  /// سحب البطاقة: يمين للاتصال، يسار للواتساب — بلا حذف (كما كان)
  Widget _swipeWrap(Map<String, dynamic> client, int index, Widget child) {
    final phone = _v(client, 'Phone');
    return Dismissible(
      key: ValueKey('client-swipe-${client['PartyID'] ?? index}'),
      direction: phone.isNotEmpty
          ? DismissDirection.horizontal
          : DismissDirection.none,
      confirmDismiss: (direction) async {
        AppHaptics.tap();
        if (direction == DismissDirection.startToEnd) {
          _makePhoneCall(phone);
        } else {
          _openWhatsApp(phone);
        }
        return false; // البطاقة ترجع مكانها — السحب إجراء فقط
      },
      background: const _SwipeActionBackground(
        alignment: Alignment.centerRight,
        color: AppColors.success,
        icon: Icons.phone_rounded,
        label: 'اتصال',
      ),
      secondaryBackground: const _SwipeActionBackground(
        alignment: Alignment.centerLeft,
        color: AppColors.whatsapp,
        icon: FontAwesomeIcons.whatsapp,
        label: 'واتساب',
      ),
      child: child,
    );
  }

  Widget _buildClientCard(Map<String, dynamic> client, int index, bool isDark) {
    final name = _v(client, 'PartyName').isEmpty
        ? 'بدون اسم'
        : _v(client, 'PartyName');
    final phone = _v(client, 'Phone');
    final date = _fmtDate(client['CreatedAt'] ?? client['CreatedDate']);
    final cells = _clientCells(client);
    final permissions = PermissionService();
    final canEdit = permissions.canEdit(FormNames.partiesAdd);
    final canDelete = permissions.canDelete(FormNames.partiesAdd);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _swipeWrap(
        client,
        index,
        GestureDetector(
          onTap: () {
            AppHaptics.tap();
            _openClientCard(client);
          },
          onLongPress: () {
            AppHaptics.tap();
            _showClientOptions(client);
          },
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.classicBorder(isDark)),
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // شريط ذهبي على حافة البداية
                    Container(width: 4, color: AppColors.gold),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _avatar(name, 50, isDark),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.classicText(isDark),
                                        ),
                                      ),
                                      if (date.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.schedule_rounded,
                                              size: 13,
                                              color: AppColors.classicHint(
                                                isDark,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                date,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: AppColors.classicHint(
                                                    isDark,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (cells.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Divider(
                                height: 1,
                                color: AppColors.classicBorder(isDark),
                              ),
                              const SizedBox(height: 12),
                              _buildInfoGrid(cells, isDark),
                            ],
                            const SizedBox(height: 13),
                            Row(
                              children: [
                                if (phone.isNotEmpty) ...[
                                  _clientAction(
                                    icon: Icons.call_rounded,
                                    label: 'اتصال',
                                    color: AppColors.classicSuccess(isDark),
                                    isDark: isDark,
                                    onTap: () => _makePhoneCall(phone),
                                  ),
                                  const SizedBox(width: 6),
                                  _clientAction(
                                    icon: Icons.chat_rounded,
                                    faIcon: FontAwesomeIcons.whatsapp,
                                    label: 'واتساب',
                                    color: AppColors.classicSuccess(isDark),
                                    isDark: isDark,
                                    onTap: () => _openWhatsApp(phone),
                                  ),
                                  const SizedBox(width: 6),
                                  _clientAction(
                                    icon: Icons.copy_rounded,
                                    label: 'نسخ',
                                    color: AppColors.classicGold(isDark),
                                    isDark: isDark,
                                    onTap: () => _copyToClipboard(phone),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                if (canEdit) ...[
                                  _clientAction(
                                    icon: Icons.edit_rounded,
                                    label: 'تعديل',
                                    color: AppColors.classicInfo(isDark),
                                    isDark: isDark,
                                    onTap: () => _openEditClient(client),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                if (canDelete) ...[
                                  _clientAction(
                                    icon: Icons.delete_outline_rounded,
                                    label: 'حذف',
                                    color: AppColors.classicError(isDark),
                                    isDark: isDark,
                                    onTap: () => _confirmDelete(client),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                _clientAction(
                                  icon: Icons.contact_page_rounded,
                                  label: 'بطاقة العميل',
                                  color: Colors.white,
                                  isDark: isDark,
                                  filled: true,
                                  onTap: () => _openClientCard(client),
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
        ),
      ),
    );
  }

  // ── عرض الشبكة ──
  // كارت ممتلئ بمعلومات العميل الحقيقية (الفارغ مخفي) وبلا فراغ ميت.
  Widget _buildClientGridCard(
    Map<String, dynamic> client,
    int index,
    bool isDark,
  ) {
    final name = _v(client, 'PartyName').isEmpty
        ? 'بدون اسم'
        : _v(client, 'PartyName');
    final phone = _v(client, 'Phone');
    final date = _fmtDate(client['CreatedAt'] ?? client['CreatedDate']);

    Widget line(IconData icon, String text, {bool ltr = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.classicText2(isDark)),
          const SizedBox(width: 5),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Directionality(
                textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return GestureDetector(
      onTap: () {
        AppHaptics.tap();
        _openClientCard(client);
      },
      onLongPress: () {
        AppHaptics.tap();
        _showClientOptions(client);
      },
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.classicBorder(isDark)),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.06),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 4, color: AppColors.gold),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _avatar(name, 38, isDark),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.2,
                                fontWeight: FontWeight.w900,
                                color: AppColors.classicText(isDark),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Divider(
                        height: 1,
                        color: AppColors.classicBorder(isDark),
                      ),
                      const SizedBox(height: 8),
                      if (phone.isNotEmpty)
                        line(Icons.phone_iphone_rounded, phone, ltr: true),
                      if (_v(client, 'Phone2').isNotEmpty)
                        line(
                          Icons.phone_android_rounded,
                          _v(client, 'Phone2'),
                          ltr: true,
                        ),
                      if (_v(client, 'Email').isNotEmpty)
                        line(
                          Icons.alternate_email_rounded,
                          _v(client, 'Email'),
                          ltr: true,
                        ),
                      if (_v(client, 'ContactPerson').isNotEmpty)
                        line(
                          Icons.person_outline_rounded,
                          'جهة الاتصال: ${_v(client, 'ContactPerson')}',
                        ),
                      if (_v(client, 'Address').isNotEmpty)
                        line(Icons.location_on_outlined, _v(client, 'Address')),
                      if (_v(client, 'NationalID').isNotEmpty)
                        line(
                          Icons.badge_outlined,
                          'الرقم القومي: ${_v(client, 'NationalID')}',
                        ),
                      if (_v(client, 'FloorNumber').isNotEmpty)
                        line(
                          Icons.apartment_rounded,
                          'رقم الدور: ${_v(client, 'FloorNumber')}',
                        ),
                      if (_v(client, 'Notes').isNotEmpty)
                        line(Icons.notes_rounded, _v(client, 'Notes')),
                      if (date.isNotEmpty) line(Icons.schedule_rounded, date),
                      const Spacer(),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (phone.isNotEmpty) ...[
                            _clientAction(
                              icon: Icons.call_rounded,
                              label: 'اتصال',
                              color: AppColors.classicSuccess(isDark),
                              isDark: isDark,
                              onTap: () => _makePhoneCall(phone),
                            ),
                            const SizedBox(width: 6),
                            _clientAction(
                              icon: Icons.chat_rounded,
                              faIcon: FontAwesomeIcons.whatsapp,
                              label: 'واتساب',
                              color: AppColors.classicSuccess(isDark),
                              isDark: isDark,
                              onTap: () => _openWhatsApp(phone),
                            ),
                            const SizedBox(width: 6),
                          ],
                          _clientAction(
                            icon: Icons.contact_page_rounded,
                            label: 'بطاقة العميل',
                            color: Colors.white,
                            isDark: isDark,
                            filled: true,
                            onTap: () => _openClientCard(client),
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
    );
  }

  // ── العرض المضغوط ──
  // صف نظيف المحاذاة: اسم، هاتف LTR، عنوان/جهة اتصال، تاريخ.
  Widget _buildClientCompactRow(
    Map<String, dynamic> client,
    int index,
    bool isDark,
  ) {
    final name = _v(client, 'PartyName').isEmpty
        ? 'بدون اسم'
        : _v(client, 'PartyName');
    final phone = _v(client, 'Phone');
    final sub = [
      if (_v(client, 'Address').isNotEmpty) _v(client, 'Address'),
      if (_v(client, 'ContactPerson').isNotEmpty) _v(client, 'ContactPerson'),
    ].join(' • ');
    final date = _fmtDate(client['CreatedAt'] ?? client['CreatedDate']);
    Widget iconBtn(Widget icon, VoidCallback onTap) => GestureDetector(
      onTap: () {
        AppHaptics.tap();
        onTap();
      },
      child: Container(
        width: 37,
        height: 37,
        decoration: BoxDecoration(
          color: AppColors.classicBg(isDark),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppColors.classicBorder(isDark)),
        ),
        child: Center(child: icon),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _swipeWrap(
        client,
        index,
        GestureDetector(
          onTap: () {
            AppHaptics.tap();
            _openClientCard(client);
          },
          onLongPress: () {
            AppHaptics.tap();
            _showClientOptions(client);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _avatar(name, 42, isDark),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w900,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                      if (phone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              Icons.phone_iphone_rounded,
                              size: 13,
                              color: AppColors.classicText2(isDark),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    phone,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.classicText2(isDark),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (sub.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.classicHint(isDark),
                          ),
                        ),
                      ],
                      if (date.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 13,
                              color: AppColors.classicText2(isDark),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                date,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.classicText2(isDark),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (phone.isNotEmpty) ...[
                  iconBtn(
                    Icon(
                      Icons.call_rounded,
                      size: 18,
                      color: AppColors.classicSuccess(isDark),
                    ),
                    () => _makePhoneCall(phone),
                  ),
                  const SizedBox(width: 6),
                  iconBtn(
                    FaIcon(
                      FontAwesomeIcons.whatsapp,
                      size: 18,
                      color: AppColors.classicSuccess(isDark),
                    ),
                    () => _openWhatsApp(phone),
                  ),
                  const SizedBox(width: 6),
                ],
                iconBtn(
                  Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.classicGold(isDark),
                  ),
                  () => _openClientCard(client),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoGrid(
    List<(IconData, String, String, bool)> cells,
    bool isDark,
  ) {
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 2) {
      final pair = cells.skip(i).take(2).toList();
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _infoCell(pair[0], isDark)),
              if (pair.length == 2) ...[
                VerticalDivider(
                  width: 22,
                  thickness: 1,
                  color: AppColors.classicBorder(isDark),
                ),
                Expanded(child: _infoCell(pair[1], isDark)),
              ] else
                const Spacer(),
            ],
          ),
        ),
      );
      if (i + 2 < cells.length) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Divider(height: 1, color: AppColors.classicBorder(isDark)),
          ),
        );
      }
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }

  Widget _infoCell((IconData, String, String, bool) cell, bool isDark) {
    final (icon, label, value, ltr) = cell;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: AppColors.classicText2(isDark)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.classicHint(isDark),
                ),
              ),
              const SizedBox(height: 2),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Directionality(
                  textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
                  child: Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _clientAction({
    required IconData icon,
    FaIconData? faIcon,
    required String label,
    required Color color,
    required bool isDark,
    bool filled = false,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
          decoration: BoxDecoration(
            color: filled
                ? AppColors.navy
                : color.withValues(alpha: isDark ? 0.16 : 0.10),
            borderRadius: BorderRadius.circular(13),
            border: filled && isDark
                ? Border.all(color: AppColors.gold.withValues(alpha: 0.45))
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (faIcon != null)
                FaIcon(faIcon, size: 19, color: color)
              else
                Icon(icon, size: 19, color: color),
              const SizedBox(height: 4),
              // الاسم يصغر ولا يُقص أبدًا مهما كبر خط الإعدادات
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════
  // ورقة تفاصيل العميل — كل الحقول الحقيقية، والفارغ مخفي
  // ══════════════════════════════════════════════
  void _showClientDetails(Map<String, dynamic> client) {
    final isDark = _isDark;
    final name = _v(client, 'PartyName');
    final phone = _v(client, 'Phone');
    final date = _fmtDate(client['CreatedAt'] ?? client['CreatedDate']);
    final cells = _clientCells(client);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (ctx, scrollController) => Container(
          decoration: BoxDecoration(
            color: AppColors.classicCard(isDark),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                20 + MediaQuery.of(ctx).padding.bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.classicBorder(isDark),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(child: _avatar(name, 80, isDark)),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.classicText(isDark),
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (date.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: AppColors.classicHint(isDark),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            date,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.classicHint(isDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  Divider(height: 1, color: AppColors.classicBorder(isDark)),
                  const SizedBox(height: AppSpacing.lg),
                  if (cells.isEmpty)
                    Text(
                      'لا توجد بيانات إضافية',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.classicHint(isDark),
                        fontSize: 13,
                      ),
                    )
                  else
                    _buildInfoGrid(cells, isDark),
                  const SizedBox(height: AppSpacing.xl),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _openEditClient(client);
                          },
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('تعديل', maxLines: 1),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.gold,
                            foregroundColor: AppColors.navy,
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.all(AppRadius.sm),
                            ),
                          ),
                        ),
                      ),
                      if (phone.isNotEmpty) ...[
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              AppHaptics.tap();
                              Navigator.pop(ctx);
                              _makePhoneCall(phone);
                            },
                            icon: const Icon(Icons.call_rounded, size: 18),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('اتصال', maxLines: 1),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.classicSuccess(isDark),
                              side: BorderSide(
                                color: AppColors.classicSuccess(isDark),
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.md,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.all(AppRadius.sm),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showClientOptions(Map<String, dynamic> client) {
    final permissions = PermissionService();
    final isDark = _isDark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(ctx).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.classicBorder(isDark),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            ListTile(
              leading: Icon(
                Icons.visibility_outlined,
                color: AppColors.classicGold(isDark),
              ),
              title: Text(
                'تفاصيل سريعة',
                style: TextStyle(color: AppColors.classicText(isDark)),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _showClientDetails(client);
              },
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            if (permissions.canEdit(FormNames.partiesAdd))
              ListTile(
                leading: Icon(
                  Icons.edit_rounded,
                  color: AppColors.classicGold(isDark),
                ),
                title: Text(
                  'تعديل',
                  style: TextStyle(color: AppColors.classicText(isDark)),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _openEditClient(client);
                },
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              ),
            if (permissions.canDelete(FormNames.partiesAdd))
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.classicError(isDark),
                ),
                title: Text(
                  'حذف',
                  style: TextStyle(color: AppColors.classicError(isDark)),
                ),
                onTap: () {
                  AppHaptics.tap();
                  Navigator.pop(ctx);
                  _confirmDelete(client);
                },
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              ),
            if (!permissions.canEdit(FormNames.partiesAdd) &&
                !permissions.canDelete(FormNames.partiesAdd))
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  'ليس لديك صلاحيات للتعديل أو الحذف',
                  style: TextStyle(color: AppColors.classicText2(isDark)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(Map<String, dynamic> client) {
    final isDark = _isDark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.classicCard(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.xl),
        ),
        title: Text(
          'تأكيد الحذف',
          style: TextStyle(
            color: AppColors.classicText(isDark),
            fontWeight: FontWeight.w900,
          ),
        ),
        content: Text(
          'هل تريد حذف "${client['PartyName']}"؟',
          style: TextStyle(color: AppColors.classicText2(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'إلغاء',
              style: TextStyle(color: AppColors.classicText2(isDark)),
            ),
          ),
          TextButton(
            onPressed: () async {
              AppHaptics.tap();
              Navigator.pop(ctx);
              await _deleteClient(client['PartyID']);
            },
            child: Text(
              'حذف',
              style: TextStyle(
                color: AppColors.classicError(isDark),
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteClient(int id) async {
    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/api/clients/$id'),
        headers: SessionService.instance.authHeaders,
      );
      final result = jsonDecode(res.body);

      if (result['success'] == true) {
        AppSnackbar.show(context, 'تم الحذف بنجاح', type: AppSnackType.success);
        _refreshAll();
      } else {
        AppSnackbar.show(
          context,
          result['message'] ?? 'فشل في الحذف',
          type: AppSnackType.error,
        );
      }
    } catch (e) {
      AppSnackbar.show(context, 'فشل في الحذف', type: AppSnackType.error);
    }
  }

  Widget _buildFAB() {
    if (!PermissionService().canAdd(FormNames.partiesAdd)) {
      return const SizedBox.shrink();
    }

    return FloatingActionButton.extended(
      onPressed: _openAddClient,
      backgroundColor: AppColors.gold,
      foregroundColor: AppColors.navy,
      icon: const Icon(Icons.person_add_alt_1_rounded, color: AppColors.navy),
      label: const Text(
        'إضافة عميل',
        style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w900),
      ),
    );
  }
}

/// خلفية إجراء السحب في قائمة العملاء (اتصال / واتساب).
class _SwipeActionBackground extends StatelessWidget {
  final Alignment alignment;
  final Color color;
  final dynamic icon;
  final String label;

  const _SwipeActionBackground({
    required this.alignment,
    required this.color,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        color: color,
        borderRadius: AppRadius.all(AppRadius.xl),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon is FaIconData
              ? FaIcon(icon, color: Colors.white, size: 24)
              : Icon(icon as IconData, color: Colors.white, size: 24),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
