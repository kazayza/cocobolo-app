import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../features/home/widgets/staggered_reveal.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/design_tokens.dart';
import '../services/pipeline_service.dart';
import '../services/theme_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/design_kit.dart';
import 'add_opportunity_screen.dart';
import 'general_tasks_screen.dart';

/// بطاقة العميل — بحث بالاسم/الهاتف ثم ملف العميل وفرصته المفتوحة
/// وسجل تواصله، بهوية كوكوبولو (كحلي/ذهبي محدود/عاجي).
class ClientCardScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? initialPartyId;

  const ClientCardScreen({
    Key? key,
    required this.userId,
    required this.username,
    this.initialPartyId,
  }) : super(key: key);

  @override
  State<ClientCardScreen> createState() => _ClientCardScreenState();
}

class _ClientCardScreenState extends State<ClientCardScreen> {
  bool get _isDark => ThemeService().isDarkMode;

  // بيانات العميل
  Map<String, dynamic>? _opportunity;
  List<dynamic> _interactions = [];
  Map<String, dynamic>? _nextTask;
  int? _currentPartyId;
  int? _currentOpportunityId;

  /// صف العميل كما جاء من البحث (PartyName/Phone/CurrentStage...)
  /// يُستخدم لعرض بياناته حتى لو لا توجد فرصة مفتوحة.
  Map<String, dynamic>? _selectedClient;

  // البحث
  final TextEditingController _searchController = TextEditingController();
  List<dynamic> _searchResults = [];
  bool _isSearching = false;
  bool _showResults = false;
  bool _searchFailed = false;
  Timer? _debounce;

  // حالة التحميل
  bool _isLoading = false;
  bool _hasData = false;
  String? _error;

  static const _months = [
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

  @override
  void initState() {
    super.initState();
    if (widget.initialPartyId != null) {
      _currentPartyId = widget.initialPartyId;
      _loadClientData();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  String _s(dynamic v) => v == null ? '' : '$v'.trim();

  String get _phone => _s(_opportunity?['Phone1']).isNotEmpty
      ? _s(_opportunity?['Phone1'])
      : _s(_opportunity?['Phone']);

  String get _clientName {
    final n = _s(_opportunity?['ClientName']);
    return n.isNotEmpty ? n : _s(_selectedClient?['PartyName']);
  }

  // ===================================
  // البحث عن عميل
  // ===================================
  void _onSearchChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (query.length >= 2) {
        _performSearch(query);
      } else {
        setState(() {
          _searchResults = [];
          _showResults = false;
          _searchFailed = false;
        });
      }
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() => _isSearching = true);
    try {
      final results = await PipelineService.searchClients(query);
      if (!mounted) return;
      setState(() {
        _searchResults = results;
        _showResults = true;
        _searchFailed = false;
        _isSearching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSearching = false;
        _searchResults = [];
        _showResults = true;
        _searchFailed = true;
      });
    }
  }

  // ===================================
  // تحميل بيانات العميل
  // ===================================
  void _failLoad() {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (!_hasData) {
        _error = 'تعذر تحميل بيانات العميل، تحقق من الاتصال وحاول مرة أخرى';
      }
    });
    if (_hasData) {
      AppSnackbar.show(context, 'تعذر تحديث البيانات، تحقق من الاتصال');
    }
  }

  Future<void> _loadClientData() async {
    if (_currentPartyId == null) return;

    setState(() {
      _isLoading = true;
      _showResults = false;
      _error = null;
    });

    try {
      // نسأل الباك اند: هل العميل ده عنده فرصة مفتوحة؟
      final res = await http.get(
        Uri.parse('$baseUrl/api/opportunities/check-open/$_currentPartyId'),
        headers: SessionService.instance.authHeaders,
      );
      if (!mounted) return;

      if (res.statusCode != 200) {
        _failLoad();
        return;
      }

      final data = jsonDecode(res.body);

      // لو عنده فرصة مفتوحة
      if (data['hasOpenOpportunity'] == true && data['opportunity'] != null) {
        final oppId = data['opportunity']['OpportunityID'];
        _currentOpportunityId = oppId;

        // نجيب التفاصيل بناءً على الـ ID الصح اللي جبناه
        final results = await Future.wait([
          PipelineService.getOpportunityById(oppId),
          PipelineService.getInteractions(oppId),
          PipelineService.getNextTask(_currentPartyId!),
        ]);
        if (!mounted) return;

        setState(() {
          _opportunity = results[0] as Map<String, dynamic>?;
          _interactions = results[1] as List<dynamic>;
          _nextTask = results[2] as Map<String, dynamic>?;
          _hasData = true;
          _isLoading = false;
        });
      } else {
        // العميل موجود بس معندوش فرص مفتوحة حالياً: نعرض بياناته
        // المعروفة من البحث بدل شاشة فارغة، إن توفرت.
        final sel = _selectedClient;
        setState(() {
          _currentOpportunityId = null;
          _interactions = [];
          _nextTask = null;
          _isLoading = false;
          if (sel != null) {
            _opportunity = {
              'ClientName': sel['PartyName'],
              'Phone1': sel['Phone'],
              'Phone2': sel['Phone2'],
              'Address': sel['Address'],
              'Email': sel['Email'],
            };
            _hasData = true;
          } else {
            _opportunity = {'ClientName': 'عميل مسجل', 'Phone1': ''};
            _hasData = false;
          }
        });
      }
    } catch (e) {
      _failLoad();
    }
  }

  // تحميل بيانات العميل مباشرة من نتيجة البحث
  Future<void> _loadClientDataDirect(Map<String, dynamic> client) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final oppId = client['OpenOpportunityID'];

      if (oppId != null) {
        _currentOpportunityId = oppId;

        final results = await Future.wait([
          PipelineService.getOpportunityById(oppId),
          PipelineService.getInteractions(oppId),
        ]);
        if (!mounted) return;

        setState(() {
          _opportunity = results[0] as Map<String, dynamic>?;
          _interactions = results[1] as List<dynamic>;
          _hasData = true;
          _isLoading = false;
        });
      } else {
        // عميل بدون فرصة مفتوحة
        setState(() {
          _opportunity = {
            'ClientName': client['PartyName'],
            'Phone1': client['Phone'],
            'Phone2': client['Phone2'],
            'Address': client['Address'],
            'Email': client['Email'],
          };
          _interactions = [];
          _hasData = true;
          _isLoading = false;
        });
      }
    } catch (e) {
      _failLoad();
    }
  }

  // ===================================
  // واجهة المستخدم
  // ===================================
  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frmClientCard'),
        backgroundColor: AppColors.classicBg(_isDark),
        body: Column(
          children: [
            StaggeredReveal(index: 0, child: _buildHeader()),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const AppLoading();
    if (_error != null && !_hasData) {
      return AppError(message: _error!, onRetry: _loadClientData);
    }
    if (!_hasData && _currentPartyId == null) return _buildEmptyState();
    if (!_hasData) return _buildNoOpportunityState();
    return RefreshIndicator(
      color: AppColors.gold,
      onRefresh: _loadClientData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
        children: [
          StaggeredReveal(index: 1, child: _buildClientInfoCard()),
          const SizedBox(height: 12),
          StaggeredReveal(index: 2, child: _buildOpportunityInfoCard()),
          const SizedBox(height: 12),
          StaggeredReveal(index: 3, child: _buildNextTaskCard()),
          const SizedBox(height: 12),
          StaggeredReveal(index: 4, child: _buildInteractionsCard()),
          const SizedBox(height: 12),
          StaggeredReveal(index: 5, child: _buildActionButtons()),
        ],
      ),
    );
  }

  // ===================================
  // الهيدر الكحلي بعرض الشاشة: شريط علوي + هوية العميل + بحث
  // ===================================
  Widget _buildHeader() {
    final topPad = MediaQuery.of(context).padding.top;
    final canPop = Navigator.of(context).canPop();
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: AppGradients.identityHeader,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (canPop)
                  _headerIconButton(
                    Icons.arrow_forward_rounded,
                    'رجوع',
                    () => Navigator.pop(context),
                  )
                else
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const AppDrawerMenuButton(color: Color(0xFFF1EDE2)),
                  ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'بطاقة العميل',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: Color(0xFFF1EDE2),
                    ),
                  ),
                ),
                // إنشاء سريع: تكليف عام مربوط مسبقًا بهذا العميل (بلازور:
                // زر «تكليف جديد» على ملف العميل من CreateGeneralTaskDialog)
                if (_currentPartyId != null) ...[
                  const SizedBox(width: 8),
                  _headerIconButton(Icons.add_task_rounded, 'تكليف جديد', () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => GeneralTasksScreen(
                          userId: widget.userId,
                          username: widget.username,
                          presetLinkedType: 'Customer',
                          presetLinkedId: _currentPartyId,
                          autoOpenCreate: true,
                        ),
                      ),
                    );
                  }, gold: true),
                  const SizedBox(width: 8),
                  _headerIconButton(
                    Icons.refresh_rounded,
                    'تحديث',
                    _isLoading ? null : _loadClientData,
                    gold: true,
                  ),
                ],
              ],
            ),
            if (_hasData) ...[const SizedBox(height: 20), _buildIdentity()],
            const SizedBox(height: 16),
            _buildSearchField(),
            if (_showResults) _buildSearchResults(),
          ],
        ),
      ),
    );
  }

  Widget _headerIconButton(
    IconData icon,
    String tooltip,
    VoidCallback? onTap, {
    bool gold = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                AppHaptics.tap();
                onTap();
              },
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
          ),
          child: Icon(
            icon,
            size: 20,
            color: gold ? AppColors.goldLight : const Color(0xFFF1EDE2),
          ),
        ),
      ),
    );
  }

  // هوية العميل: أفاتار بحلقة ذهبية / اسم كبير / رقم ذهبي LTR / شارات
  Widget _buildIdentity() {
    final name = _clientName;
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().substring(0, 1).toUpperCase();
    final phone = _phone;
    final stageNameAr = _s(_opportunity?['StageNameAr']);
    final currentStage = _s(_selectedClient?['CurrentStage']);
    final sourceName = _s(_opportunity?['SourceNameAr']);
    final employeeName = _s(_opportunity?['EmployeeName']);
    final stageColor = _stageColor();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.gold, width: 2.5),
              ),
              child: Center(
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: AppColors.goldLight,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.25,
                    ),
                  ),
                  if (phone.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          phone,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                            color: AppColors.goldLight,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (stageNameAr.isNotEmpty)
                        _badge(stageNameAr, stageColor, filled: true),
                      if (currentStage.isNotEmpty &&
                          currentStage != stageNameAr)
                        _badge(currentStage, AppColors.goldLight),
                      if (_currentOpportunityId == null)
                        _badge('لا توجد فرصة مفتوحة', AppColors.goldLight),
                      if (sourceName.isNotEmpty) _sourceChip(sourceName),
                      if (employeeName.isNotEmpty)
                        _metaChip(
                          Icons.person_outline_rounded,
                          'الموظف: $employeeName',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        if (phone.isNotEmpty) ...[
          const SizedBox(height: 16),
          Divider(
            height: 1,
            thickness: 1,
            color: AppColors.gold.withValues(alpha: 0.28),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _quickAction(
                  const Icon(
                    Icons.call_rounded,
                    size: 20,
                    color: AppColors.infoLight,
                  ),
                  'اتصال',
                  AppColors.infoLight,
                  () => _makeCall(phone),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _quickAction(
                  const FaIcon(
                    FontAwesomeIcons.whatsapp,
                    size: 20,
                    color: AppColors.whatsapp,
                  ),
                  'واتساب',
                  AppColors.whatsapp,
                  () => _openWhatsApp(phone),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _quickAction(
                  const Icon(
                    Icons.copy_rounded,
                    size: 20,
                    color: Colors.white70,
                  ),
                  'نسخ الرقم',
                  Colors.white70,
                  () async {
                    await Clipboard.setData(ClipboardData(text: phone));
                    if (mounted) {
                      AppSnackbar.show(
                        context,
                        'تم نسخ الرقم',
                        type: AppSnackType.info,
                        backgroundColor: AppColors.gold,
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _badge(String label, Color color, {bool filled = false}) {
    // لون المرحلة قد يكون داكنًا لا يُقرأ على الكحلي — يُفتَّح
    final ink = color.computeLuminance() < 0.18
        ? Color.lerp(color, Colors.white, 0.45)!
        : color;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width - 32,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: filled
              ? ink.withValues(alpha: 0.22)
              : Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: ink.withValues(alpha: 0.55)),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w900,
            color: ink,
          ),
        ),
      ),
    );
  }

  Widget _metaChip(IconData icon, String text) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width - 32,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AppColors.goldLight),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.3,
                  color: Color(0xFFF1EDE2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // خانة إجراء بالهيدر: الاسم يصغر بـ FittedBox ولا يُقص أبدًا
  Widget _quickAction(
    Widget icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return Material(
      color: color.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.38)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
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

  // ===================================
  // البحث داخل الهيدر
  // ===================================
  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      textDirection: TextDirection.rtl,
      style: const TextStyle(color: Color(0xFFF1EDE2)),
      decoration: InputDecoration(
        hintText: 'ابحث بالاسم أو رقم التليفون...',
        hintStyle: const TextStyle(color: Colors.white60),
        prefixIcon: _isSearching
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.goldLight,
                  ),
                ),
              )
            : const Icon(Icons.search_rounded, color: AppColors.goldLight),
        suffixIcon: _searchController.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
                onPressed: () {
                  AppHaptics.tap();
                  _searchController.clear();
                  setState(() {
                    _searchResults = [];
                    _showResults = false;
                    _searchFailed = false;
                  });
                },
              )
            : null,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.gold.withValues(alpha: 0.35)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.gold.withValues(alpha: 0.35)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.gold, width: 2),
        ),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.08),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
      onChanged: (v) {
        setState(() {}); // لإظهار/إخفاء زر المسح
        _onSearchChanged(v);
      },
    );
  }

  Widget _buildSearchResults() {
    if (_searchResults.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          _searchFailed
              ? 'تعذر البحث، تحقق من الاتصال وحاول مرة أخرى'
              : 'لم يتم العثور على نتائج',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 10),
      constraints: const BoxConstraints(maxHeight: 280),
      decoration: BoxDecoration(
        color: AppColors.card(_isDark),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: _searchResults.length,
        separatorBuilder: (_, __) =>
            Divider(height: 1, color: AppColors.divider(_isDark)),
        itemBuilder: (context, index) {
          final client = Map<String, dynamic>.from(
            _searchResults[index] as Map,
          );
          final name = _s(client['PartyName']);
          final phone = _s(client['Phone']);
          final stage = _s(client['CurrentStage']);
          final stageColor = client['StageColor'] != null
              ? _hexToColor('${client['StageColor']}')
              : AppColors.classicGold(_isDark);
          final ink = _readable(stageColor);

          return InkWell(
            onTap: () {
              AppHaptics.selection();
              setState(() {
                _selectedClient = client;
                _currentPartyId = client['PartyID'];
                _currentOpportunityId = client['OpenOpportunityID'];
                _searchController.text = name;
                _showResults = false;
              });
              _loadClientDataDirect(client);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: _isDark ? 0.2 : 0.1),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.55),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        name.isEmpty ? '?' : name.substring(0, 1),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: AppColors.text(_isDark),
                          ),
                        ),
                        if (phone.isNotEmpty)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                phone,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary(_isDark),
                                ),
                              ),
                            ),
                          ),
                        if (stage.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(top: 3),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: ink.withValues(
                                alpha: _isDark ? 0.18 : 0.1,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              stage,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: ink),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_left_rounded,
                    color: AppColors.textHint(_isDark),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ===================================
  // كارت بيانات العميل — شبكة موسومة عمودين، الفارغ مخفي
  // ===================================
  Widget _buildClientInfoCard() {
    final phone1 = _phone;
    final phone2 = _s(_opportunity?['Phone2']);
    final address = _s(_opportunity?['Address']);
    final email = _s(_opportunity?['Email']);

    return _buildSection(
      'بيانات العميل',
      Icons.person_rounded,
      [
        _info('الاسم', _clientName),
        _info(
          'تليفون 1',
          phone1,
          ltr: true,
          trailing: phone1.isEmpty ? null : _phoneChips(phone1),
        ),
        _info(
          'تليفون 2',
          phone2,
          ltr: true,
          trailing: phone2.isEmpty ? null : _phoneChips(phone2),
        ),
        _info('الإيميل', email, ltr: true),
      ],
      wide: [_info('العنوان', address)],
    );
  }

  Widget _phoneChips(String phone) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIconChip(
          icon: Icons.call_rounded,
          color: AppColors.success,
          tooltip: 'اتصال',
          onTap: () => _makeCall(phone),
        ),
        const SizedBox(width: 6),
        WhatsAppChip(onTap: () => _openWhatsApp(phone)),
      ],
    );
  }

  // ===================================
  // كارت بيانات الفرصة
  // ===================================
  Widget _buildOpportunityInfoCard() {
    if (_currentOpportunityId == null) {
      return _buildSection(
        'بيانات الفرصة',
        Icons.analytics_rounded,
        const [],
        emptyText: 'لا توجد فرصة بيع مفتوحة',
      );
    }

    final stageNameAr = _s(_opportunity?['StageNameAr']);
    final sourceName = _s(_opportunity?['SourceNameAr']);
    final adTypeName = _s(_opportunity?['AdTypeNameAr']);
    final employeeName = _s(_opportunity?['EmployeeName']);
    final firstContact = _opportunity?['FirstContactDate'];
    final notes = _s(_opportunity?['Notes']);
    final guidance = _s(_opportunity?['Guidance']);
    final expectedRaw = _opportunity?['ExpectedValue'];
    final expectedValue = expectedRaw is num
        ? expectedRaw.toDouble()
        : double.tryParse('${expectedRaw ?? ''}') ?? 0;

    return _buildSection(
      'بيانات الفرصة',
      Icons.analytics_rounded,
      [
        _info('المرحلة', stageNameAr),
        _info(
          'المصدر',
          sourceName.isEmpty ? '' : _platformOf(sourceName).label,
          leading: sourceName.isEmpty ? null : _sourceIcon(sourceName),
        ),
        _info('الإعلان', adTypeName),
        _info('الموظف', employeeName),
        _info('أول تواصل', firstContact == null ? '' : _fmtDate(firstContact)),
        _info(
          'القيمة المتوقعة',
          expectedValue > 0
              ? '${NumberFormat('#,###').format(expectedValue)} ج.م'
              : '',
        ),
      ],
      wide: [_info('ملاحظات', notes), _info('توجيهات', guidance)],
      headerBadge: stageNameAr.isEmpty
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _readable(_stageColor())
                    .withValues(alpha: _isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: _readable(_stageColor()).withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                stageNameAr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: _readable(_stageColor()),
                ),
              ),
            ),
    );
  }

  // ===================================
  // كارت المتابعة القادمة
  // ===================================
  Widget _buildNextTaskCard() {
    final nextFollowUp = _opportunity?['NextFollowUpDate'];

    Color taskColor = AppColors.textHint(_isDark);
    String taskStatus = 'لا توجد متابعة';
    IconData taskIcon = Icons.event_busy_rounded;

    if (nextFollowUp != null) {
      final dt = DateTime.tryParse('$nextFollowUp');
      if (dt != null) {
        final now = DateTime.now();
        final diff = DateTime(
          dt.year,
          dt.month,
          dt.day,
        ).difference(DateTime(now.year, now.month, now.day)).inDays;

        if (diff < 0) {
          taskColor = AppColors.classicError(_isDark);
          taskStatus = 'متأخر ${diff.abs()} يوم';
          taskIcon = Icons.warning_amber_rounded;
        } else if (diff == 0) {
          taskColor = AppColors.classicWarning(_isDark);
          taskStatus = 'اليوم';
          taskIcon = Icons.today_rounded;
        } else if (diff == 1) {
          taskColor = AppColors.classicInfo(_isDark);
          taskStatus = 'غداً';
          taskIcon = Icons.event_rounded;
        } else {
          taskColor = AppColors.classicSuccess(_isDark);
          taskStatus = 'بعد $diff يوم';
          taskIcon = Icons.upcoming_rounded;
        }
      }
    }

    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: 18,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: taskColor.withValues(alpha: _isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(taskIcon, color: taskColor, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المتابعة القادمة',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary(_isDark),
                  ),
                ),
                Text(
                  nextFollowUp != null ? _fmtDate(nextFollowUp) : 'غير محددة',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.text(_isDark),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: taskColor.withValues(alpha: _isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: taskColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  taskStatus,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: taskColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===================================
  // سجل التواصل
  // ===================================
  Widget _buildInteractionsCard() {
    final shown = _interactions.length > 10 ? 10 : _interactions.length;
    return AppCard(
      padding: EdgeInsets.zero,
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: AppSectionHeader(
              title: 'سجل التواصل (${_interactions.length})',
              icon: Icons.timeline_rounded,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
            child: Divider(
              height: 1,
              thickness: 1,
              color: AppColors.gold.withValues(alpha: 0.30),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: _interactions.isEmpty
                ? Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 40,
                          color: AppColors.textHint(_isDark),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'لا يوجد سجل تواصل',
                          style: TextStyle(color: AppColors.textHint(_isDark)),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < shown; i++)
                        _buildInteractionItem(
                          Map<String, dynamic>.from(_interactions[i] as Map),
                          isLast: i == shown - 1,
                        ),
                      if (_interactions.length > 10)
                        TextButton(
                          onPressed: () {
                            AppHaptics.tap();
                            // ممكن تفتح شاشة كل التواصلات
                          },
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'عرض الكل (${_interactions.length})',
                              maxLines: 1,
                              style: TextStyle(
                                color: AppColors.classicGold(_isDark),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildInteractionItem(
    Map<String, dynamic> interaction, {
    required bool isLast,
  }) {
    final date = interaction['InteractionDate'];
    final employeeName = _s(interaction['EmployeeName']);
    final summary = _s(interaction['Summary']);
    final statusName = _s(interaction['StatusNameAr']);
    final sourceIcon = _s(interaction['SourceIcon']);
    final stageBefore = _s(interaction['StageBefore']);
    final stageAfter = _s(interaction['StageAfter']);
    final gold = AppColors.classicGold(_isDark);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(
                    alpha: _isDark ? 0.18 : 0.12,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.45),
                  ),
                ),
                child: Icon(
                  _interactionIcon(sourceIcon),
                  size: 16,
                  color: gold,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 1.5,
                    color: AppColors.gold.withValues(alpha: 0.3),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          _fmtDate(date),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: gold,
                            height: 1.35,
                          ),
                        ),
                      ),
                      if (statusName.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.gold.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              statusName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: gold),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (employeeName.isNotEmpty)
                    Text(
                      employeeName,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary(_isDark),
                        height: 1.35,
                      ),
                    ),
                  if (stageBefore.isNotEmpty &&
                      stageAfter.isNotEmpty &&
                      stageBefore != stageAfter)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.swap_horiz_rounded,
                            size: 14,
                            color: AppColors.classicWarning(_isDark),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '$stageBefore ← $stageAfter',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.classicWarning(_isDark),
                                fontWeight: FontWeight.w800,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (summary.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        summary,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.text(_isDark),
                          height: 1.45,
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
  }

  // SourceIcon يصل من الباك إيموجي — يُعرض أيقونة مهنية بدلًا منه
  IconData _interactionIcon(String raw) {
    if (raw.contains('📞') || raw.contains('☎')) return Icons.call_rounded;
    if (raw.contains('💬') || raw.contains('واتس')) return Icons.chat_rounded;
    if (raw.contains('📧') || raw.contains('✉')) return Icons.email_rounded;
    if (raw.contains('🤝') || raw.contains('👥')) {
      return Icons.handshake_rounded;
    }
    if (raw.contains('🏢') || raw.contains('🏬')) {
      return Icons.storefront_rounded;
    }
    return Icons.timeline_rounded;
  }

  // ===================================
  // أزرار الإجراءات
  // ===================================
  Widget _buildActionButtons() {
    final phone = _phone;
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _currentPartyId == null
                  ? null
                  : () {
                      AppHaptics.tap();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AddOpportunityScreen(
                            userId: widget.userId,
                            username: widget.username,
                          ),
                        ),
                      ).then((_) {
                        if (mounted) _loadClientData();
                      });
                    },
              borderRadius: BorderRadius.circular(14),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: AppColors.classicGoldGradient(_isDark),
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.add_call,
                        size: 20,
                        color: AppColors.navy,
                      ),
                      const SizedBox(width: 8),
                      const Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'تسجيل تواصل جديد',
                            maxLines: 1,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: AppColors.navy,
                            ),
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
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _secondaryButton(
                Icon(
                  Icons.call_rounded,
                  size: 22,
                  color: AppColors.classicSuccess(_isDark),
                ),
                'اتصال',
                AppColors.classicSuccess(_isDark),
                () {
                  if (phone.isNotEmpty) _makeCall(phone);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _secondaryButton(
                const FaIcon(
                  FontAwesomeIcons.whatsapp,
                  size: 22,
                  color: AppColors.whatsapp,
                ),
                'واتساب',
                AppColors.whatsapp,
                () {
                  if (phone.isNotEmpty) _openWhatsApp(phone);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _secondaryButton(
                Icon(
                  Icons.description_rounded,
                  size: 22,
                  color: AppColors.textHint(_isDark),
                ),
                'عرض سعر',
                AppColors.textHint(_isDark),
                () {
                  AppSnackbar.show(
                    context,
                    'قريباً!',
                    type: AppSnackType.info,
                    backgroundColor: AppColors.gold,
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _secondaryButton(
    Widget icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return Material(
      color: color.withValues(alpha: _isDark ? 0.15 : 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _currentPartyId == null
            ? null
            : () {
                AppHaptics.tap();
                onTap();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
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
                    fontSize: 12,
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

  // ===================================
  // قسم كارت: شبكة موسومة عمودين، خلايا فارغة مخفية
  // ===================================
  Widget _buildSection(
    String title,
    IconData icon,
    List<Widget> cells, {
    List<Widget> wide = const [],
    Widget? headerBadge,
    String? emptyText,
  }) {
    final visible = cells.where((w) => w is! SizedBox).toList();
    final visibleWide = wide.where((w) => w is! SizedBox).toList();
    final dividerColor = AppColors.textSecondary(_isDark)
        .withValues(alpha: 0.14);
    final rows = <Widget>[];
    for (var i = 0; i < visible.length; i += 2) {
      final pair = visible.skip(i).take(2).toList();
      if (rows.isNotEmpty) {
        rows.add(Divider(height: 1, thickness: 1, color: dividerColor));
        rows.add(const SizedBox(height: 10));
      }
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: pair[0]),
              if (pair.length == 2) ...[
                VerticalDivider(
                  width: 25,
                  thickness: 1,
                  indent: 2,
                  endIndent: 10,
                  color: dividerColor,
                ),
                Expanded(child: pair[1]),
              ] else
                const Expanded(child: SizedBox()),
            ],
          ),
        ),
      );
    }
    for (final w in visibleWide) {
      if (rows.isNotEmpty) {
        rows.add(Divider(height: 1, thickness: 1, color: dividerColor));
        rows.add(const SizedBox(height: 10));
      }
      rows.add(w);
    }

    return SizedBox(
      width: double.infinity,
      child: AppCard(
        padding: EdgeInsets.zero,
        radius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: AppSectionHeader(
                title: title,
                icon: icon,
                trailing: headerBadge == null
                    ? null
                    : Flexible(child: headerBadge),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              child: Divider(
                height: 1,
                thickness: 1,
                color: AppColors.gold.withValues(alpha: 0.30),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: rows.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Center(
                        child: Text(
                          emptyText ?? 'لا توجد بيانات',
                          style: TextStyle(color: AppColors.textHint(_isDark)),
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: rows,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _info(
    String label,
    dynamic value, {
    bool ltr = false,
    Widget? leading,
    Widget? trailing,
  }) {
    if (value == null || '$value'.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary(_isDark),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (leading != null) ...[leading, const SizedBox(width: 6)],
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Directionality(
                    textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
                    child: Text(
                      '$value',
                      textAlign: TextAlign.start,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.35,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text(_isDark),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===================================
  // المصدر: تسمية عربية موحدة FB/IG/WA + أيقونة أصلية جنب خليته
  // ===================================
  ({FaIconData? fa, IconData icon, String label, Color color}) _platformOf(
    String raw,
  ) {
    final v = raw.trim().toLowerCase();
    bool has(List<String> ks) => ks.any(v.contains);
    if (v == 'fb' || has(['facebook', 'فيسبوك', 'فيس بوك', 'meta', 'ميتا'])) {
      return (
        fa: FontAwesomeIcons.facebookF,
        icon: Icons.facebook,
        label: 'فيسبوك',
        color: const Color(0xFF1877F2),
      );
    }
    if (v == 'ig' ||
        v == 'insta' ||
        has(['instagram', 'انستجرام', 'إنستجرام', 'انستا'])) {
      return (
        fa: FontAwesomeIcons.instagram,
        icon: Icons.camera_alt_rounded,
        label: 'إنستجرام',
        color: const Color(0xFFE1306C),
      );
    }
    if (v == 'wa' || has(['whatsapp', 'واتساب', 'واتس'])) {
      return (
        fa: FontAwesomeIcons.whatsapp,
        icon: Icons.chat_rounded,
        label: 'واتساب',
        color: const Color(0xFF25D366),
      );
    }
    if (v == 'tt' || has(['tiktok', 'تيك توك', 'تيكتوك'])) {
      return (
        fa: FontAwesomeIcons.tiktok,
        icon: Icons.music_note_rounded,
        label: 'تيك توك',
        color: const Color(0xFFF1EDE2),
      );
    }
    if (v == 'yt' || has(['youtube', 'يوتيوب'])) {
      return (
        fa: FontAwesomeIcons.youtube,
        icon: Icons.play_circle_rounded,
        label: 'يوتيوب',
        color: const Color(0xFFFF0000),
      );
    }
    if (has(['google', 'جوجل', 'قوقل'])) {
      return (
        fa: FontAwesomeIcons.google,
        icon: Icons.search_rounded,
        label: 'جوجل',
        color: const Color(0xFF4285F4),
      );
    }
    if (has(['website', 'web', 'موقع', 'الموقع'])) {
      return (
        fa: FontAwesomeIcons.globe,
        icon: Icons.language_rounded,
        label: 'الموقع الإلكتروني',
        color: AppColors.goldLight,
      );
    }
    if (has(['manual', 'يدوي', 'يدوى'])) {
      return (
        fa: null,
        icon: Icons.edit_note_rounded,
        label: 'إدخال يدوي',
        color: AppColors.goldLight,
      );
    }
    if (has(['phone', 'call', 'اتصال', 'هاتف', 'مكالمة'])) {
      return (
        fa: null,
        icon: Icons.call_rounded,
        label: 'اتصال هاتفي',
        color: AppColors.goldLight,
      );
    }
    if (has(['referral', 'ترشيح'])) {
      return (
        fa: FontAwesomeIcons.userGroup,
        icon: Icons.group_rounded,
        label: 'ترشيح',
        color: AppColors.goldLight,
      );
    }
    if (has(['showroom', 'معرض', 'زيارة'])) {
      return (
        fa: FontAwesomeIcons.store,
        icon: Icons.storefront_rounded,
        label: 'زيارة المعرض',
        color: AppColors.goldLight,
      );
    }
    return (
      fa: null,
      icon: Icons.public_rounded,
      label: raw.trim(),
      color: AppColors.goldLight,
    );
  }

  Widget _sourceIcon(String raw) {
    final pl = _platformOf(raw);
    final ink = _readable(pl.color);
    return pl.fa != null
        ? FaIcon(pl.fa, size: 15, color: ink)
        : Icon(pl.icon, size: 15, color: ink);
  }

  Widget _sourceChip(String raw) {
    final pl = _platformOf(raw);
    // الشريحة على هيدر كحلي: اللون الداكن يُفتَّح
    final ink = pl.color.computeLuminance() < 0.18
        ? Color.lerp(pl.color, Colors.white, 0.45)!
        : pl.color;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width - 32,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: ink.withValues(alpha: 0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pl.fa != null)
              FaIcon(pl.fa, size: 14, color: ink)
            else
              Icon(pl.icon, size: 14, color: ink),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                'المصدر: ${pl.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===================================
  // حالات الفراغ
  // ===================================
  Widget _buildEmptyState() {
    return _stateBox(
      Icons.person_search_rounded,
      'ابحث عن عميل لعرض بياناته',
      'يمكنك البحث بالاسم أو رقم التليفون',
    );
  }

  Widget _buildNoOpportunityState() {
    return _stateBox(
      Icons.info_outline_rounded,
      'لا توجد بيانات لهذا العميل',
      'لا توجد فرصة بيع مفتوحة لهذا العميل حالياً',
    );
  }

  Widget _stateBox(IconData icon, String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.4),
                ),
              ),
              child: Icon(
                icon,
                size: 40,
                color: AppColors.classicGold(_isDark),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: AppColors.text(_isDark),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textHint(_isDark),
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===================================
  // Helpers
  // ===================================

  /// تاريخ عربي مقروء في سطر واحد (21 ديسمبر 2026 • 1:49 ص).
  String _fmtDate(dynamic v) {
    if (v == null || '$v'.trim().isEmpty) return '';
    final dt = DateTime.tryParse('$v')?.toLocal();
    if (dt == null) return '$v'.trim();
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour < 12 ? 'ص' : 'م';
    return '${dt.day} ${_months[dt.month - 1]} ${dt.year} • '
        '$hour12:$minute $period';
  }

  Color _stageColor() {
    final raw = _opportunity?['StageColor'] ?? _selectedClient?['StageColor'];
    return raw == null ? AppColors.gold : _hexToColor('$raw');
  }

  /// لون مقروء على سطح الكارت/الهيدر في الوضعين.
  Color _readable(Color c) {
    if (_isDark && c.computeLuminance() < 0.18) {
      return Color.lerp(c, Colors.white, 0.45)!;
    }
    if (!_isDark && c.computeLuminance() > 0.72) {
      return Color.lerp(c, AppColors.navy, 0.45)!;
    }
    return c;
  }

  Color _hexToColor(String hex) {
    var h = hex.replaceAll('#', '').trim();
    if (h.length == 6) h = 'FF$h';
    final v = int.tryParse(h, radix: 16);
    return v == null ? AppColors.gold : Color(v);
  }

  Future<void> _makeCall(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _openWhatsApp(String phone) async {
    // تنظيف الرقم
    String formattedPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (formattedPhone.startsWith('0')) {
      formattedPhone = '2$formattedPhone';
    }

    // استخدام الرابط المباشر للتطبيق
    final uri = Uri.parse('whatsapp://send?phone=$formattedPhone');

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        // Fallback: لو مفيش واتساب، نفتح المتصفح
        final webUri = Uri.parse('https://wa.me/$formattedPhone');
        if (await canLaunchUrl(webUri)) {
          await launchUrl(webUri, mode: LaunchMode.externalApplication);
        } else {
          throw 'Could not launch WhatsApp';
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, 'فشل فتح الواتساب، تأكد من تثبيت التطبيق');
      }
    }
  }
}
