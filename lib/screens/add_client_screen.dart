import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:http/http.dart' as http;

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/design_tokens.dart';
import '../widgets/design_kit.dart';

/// إضافة / تعديل عميل — نفس حقول ومنطق نموذج بلازور حرفيًا،
/// بهوية كوكوبولو (كحلي/ذهبي محدود/عاجي) وخط إعدادات المستخدم كما هو.
class AddClientScreen extends StatefulWidget {
  final String username;
  final Map<String, dynamic>? existingClient;

  const AddClientScreen({
    super.key,
    required this.username,
    this.existingClient,
  });

  @override
  State<AddClientScreen> createState() => _AddClientScreenState();
}

class _AddClientScreenState extends State<AddClientScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  bool _isLoadingData = true;
  bool _isCheckingPhone = false;

  // Controllers
  final _nameController = TextEditingController();
  final _contactPersonController = TextEditingController();
  final _jobTitleController = TextEditingController();
  final _phoneController = TextEditingController();
  final _phone2Controller = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _areaController = TextEditingController();
  final _nationalIdController = TextEditingController();
  final _floorNumberController = TextEditingController();
  final _taxNumberController = TextEditingController();
  final _openingBalanceController = TextEditingController();
  final _notesController = TextEditingController();
  final _clientSearchController = TextEditingController();
  final _parentSearchController = TextEditingController();

  // القوائم المنسدلة — من جداول بلازور نفسها عبر وحدة العملاء
  List<dynamic> referralSources = [];
  List<dynamic> partyTypes = [];
  List<dynamic> salesStages = [];
  List<dynamic> contactSources = [];
  List<dynamic> clientsList = [];
  List<dynamic> filteredClientsList = [];
  List<dynamic> parentResults = [];

  int? selectedReferralSourceId;
  int? selectedReferralClientId;
  String? selectedReferralClientName;
  int selectedPartyType = 1;
  int? selectedStageId;
  int? selectedContactSourceId;
  int? selectedParentPartyId;
  String? selectedParentPartyName;
  // نوع الرصيد الافتتاحي كما في بلازور: D = مدين / C = دائن
  String _balanceType = 'D';

  // جهات الاتصال (PartyContacts) — مرآة قسم بلازور الرابع
  final List<_PartyContactRow> _contacts = [];

  // رسائل التحقق من الهاتف
  String? phoneError;
  String? phone2Error;

  bool get isEditing => widget.existingClient != null;

  // ═══════════════ ألوان نص/سطح صريحة (تباين مضمون فاتح/داكن) ═══════════════
  // كل سطح في هذه الشاشة له لون نص مقترن به صراحة، من غير اعتماد على
  // colorScheme — حتى لا يختفي نص القوائم والورقات في أي وضع.
  static const _cream = Color(0xFFF1EDE2);
  static const _ivory = Color(0xFFF7F1E5);
  static const _navyInk = Color(0xFF102139);
  static const _darkSurface = Color(0xFF172B49);

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  /// لون النص الأساسي فوق أسطح هذه الشاشة.
  Color get _ink => _isDark ? _cream : _navyInk;

  /// لون النص الثانوي (تسميات/تلميحات) — مقروء فوق نفس الأسطح.
  Color get _inkSoft =>
      _isDark ? const Color(0xFFC9D2E0) : const Color(0xFF51617A);

  /// خلفية الحقول: مميزة عن بطاقة القسم في الوضعين (عاجي دافئ
  /// نهارًا، كحلي أفتح ليلًا) حتى تُرى الحقول فوق البطاقة بوضوح.
  Color get _fieldFill =>
      _isDark ? const Color(0xFF1E3658) : const Color(0xFFFBF7EC);

  /// خلفية بطاقات الأقسام.
  Color get _cardFill => _isDark ? _darkSurface : Colors.white;

  /// حدود الحقول غير المركّزة.
  Color get _outline => _isDark
      ? Colors.white.withValues(alpha: 0.18)
      : _navyInk.withValues(alpha: 0.18);

  /// الذهبي المقروء كنص/أيقونة فوق السطح الحالي.
  Color get _goldInk => _isDark ? AppColors.goldLight : AppColors.goldDark;

  /// أيقونات الحقول: كحلي في الفاتح، ذهبي فاتح في الداكن.
  Color get _iconInk => _isDark ? AppColors.goldLight : AppColors.navy;

  /// لون الخطأ المقروء فوق سطح الحقل في الوضعين.
  Color get _errorInk => _isDark ? const Color(0xFFFF9E8A) : AppColors.error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _contactPersonController.dispose();
    _jobTitleController.dispose();
    _phoneController.dispose();
    _phone2Controller.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _areaController.dispose();
    _nationalIdController.dispose();
    _floorNumberController.dispose();
    _taxNumberController.dispose();
    _openingBalanceController.dispose();
    _notesController.dispose();
    _clientSearchController.dispose();
    _parentSearchController.dispose();
    for (final c in _contacts) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      // جلب مصادر الإحالة
      final sourcesRes = await http.get(
        Uri.parse('$baseUrl/api/clients/referral-sources'),
        headers: SessionService.instance.authHeaders,
      );
      if (sourcesRes.statusCode == 200) {
        referralSources = jsonDecode(sourcesRes.body);
      }

      // جلب قائمة العملاء
      final clientsRes = await http.get(
        Uri.parse('$baseUrl/api/clients/list'),
        headers: SessionService.instance.authHeaders,
      );
      if (clientsRes.statusCode == 200) {
        clientsList = jsonDecode(clientsRes.body);
        filteredClientsList = clientsList;
      }

      // القوائم المرجعية لنموذج بلازور (أنواع الطرف/المراحل/مصادر التواصل)
      final typesRes = await http.get(
        Uri.parse('$baseUrl/api/clients/party-types'),
        headers: SessionService.instance.authHeaders,
      );
      if (typesRes.statusCode == 200) {
        partyTypes = jsonDecode(typesRes.body);
      }
      final stagesRes = await http.get(
        Uri.parse('$baseUrl/api/clients/sales-stages'),
        headers: SessionService.instance.authHeaders,
      );
      if (stagesRes.statusCode == 200) {
        salesStages = jsonDecode(stagesRes.body);
      }
      final contactSourcesRes = await http.get(
        Uri.parse('$baseUrl/api/clients/contact-sources'),
        headers: SessionService.instance.authHeaders,
      );
      if (contactSourcesRes.statusCode == 200) {
        contactSources = jsonDecode(contactSourcesRes.body);
      }

      // تعبئة البيانات لو في وضع التعديل — من قراءة التفاصيل الكاملة
      // (مع جهات الاتصال) لا من صف القائمة
      if (isEditing) {
        await _loadEditDetail();
      }

      if (!mounted) return;
      setState(() => _isLoadingData = false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingData = false);
      _showErrorSnackBar('فشل في تحميل البيانات');
    }
  }

  Future<void> _loadEditDetail() async {
    final partyId = widget.existingClient!['PartyID'];
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/clients/$partyId'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        final detail = jsonDecode(res.body);
        if (detail is Map<String, dynamic> && detail['PartyID'] != null) {
          _fillExistingData(detail);
          return;
        }
      }
    } catch (_) {
      // يسقط للاحتياطي تحت
    }
    // احتياطي: صف القائمة كما كان
    _fillExistingData(widget.existingClient!);
  }

  void _fillExistingData(Map<String, dynamic> client) {
    _nameController.text = client['PartyName'] ?? '';
    _contactPersonController.text = client['ContactPerson'] ?? '';
    _jobTitleController.text = client['JobTitle'] ?? '';
    _phoneController.text = client['Phone'] ?? '';
    _phone2Controller.text = client['Phone2'] ?? '';
    _emailController.text = client['Email'] ?? '';
    _addressController.text = client['Address'] ?? '';
    _cityController.text = client['City'] ?? '';
    _areaController.text = client['Area'] ?? '';
    _nationalIdController.text = client['NationalID']?.toString() ?? '';
    _floorNumberController.text = client['FloorNumber']?.toString() ?? '';
    _taxNumberController.text = client['TaxNumber'] ?? '';
    _notesController.text = client['Notes'] ?? '';
    final opening = client['OpeningBalance'];
    if (opening != null &&
        num.tryParse(opening.toString()) != null &&
        num.parse(opening.toString()) != 0) {
      _openingBalanceController.text = opening.toString();
    }
    _balanceType = client['BalanceType']?.toString() == 'C' ? 'C' : 'D';
    if (client['PartyType'] != null) {
      selectedPartyType = int.tryParse(client['PartyType'].toString()) ?? 1;
    }
    selectedStageId = client['StageId'] != null
        ? int.tryParse(client['StageId'].toString())
        : null;
    selectedContactSourceId = client['ContactSourceId'] != null
        ? int.tryParse(client['ContactSourceId'].toString())
        : null;
    selectedParentPartyId = client['ParentPartyId'] != null
        ? int.tryParse(client['ParentPartyId'].toString())
        : null;
    selectedParentPartyName = client['ParentPartyName']?.toString();

    // جهات الاتصال من قراءة التفاصيل
    _contacts.clear();
    final contacts = client['Contacts'];
    if (contacts is List) {
      for (final c in contacts) {
        if (c is Map) {
          _contacts.add(
            _PartyContactRow.fromJson(Map<String, dynamic>.from(c)),
          );
        }
      }
    }

    // مصدر الإحالة
    if (client['ReferralSourceID'] != null) {
      selectedReferralSourceId = int.tryParse(
        client['ReferralSourceID'].toString(),
      );
    }

    // العميل المُحيل
    if (client['ReferralSourceClient'] != null) {
      selectedReferralClientId = int.tryParse(
        client['ReferralSourceClient'].toString(),
      );
      final referralClient = clientsList.firstWhere(
        (c) => c['PartyID'] == client['ReferralSourceClient'],
        orElse: () => <String, dynamic>{},
      );
      if (referralClient.isNotEmpty) {
        selectedReferralClientName = referralClient['PartyName'];
      }
    }
  }

  // التحقق من تكرار رقم الهاتف
  Future<void> _checkPhoneExists(String phone, {bool isPhone2 = false}) async {
    if (phone.isEmpty || phone.length < 11) {
      setState(() {
        if (isPhone2) {
          phone2Error = null;
        } else {
          phoneError = null;
        }
      });
      return;
    }

    setState(() => _isCheckingPhone = true);

    try {
      String url = '$baseUrl/api/clients/check-phone?';
      if (isPhone2) {
        url += 'phone2=$phone';
      } else {
        url += 'phone=$phone';
      }

      if (isEditing) {
        url += '&excludeId=${widget.existingClient!['PartyID']}';
      }

      final res = await http.get(
        Uri.parse(url),
        headers: SessionService.instance.authHeaders,
      );
      final result = jsonDecode(res.body);

      if (!mounted) return;
      setState(() {
        if (result['exists'] == true) {
          final clientName = result['client']['PartyName'];
          if (isPhone2) {
            phone2Error = 'الرقم مسجل للعميل: $clientName';
          } else {
            phoneError = 'الرقم مسجل للعميل: $clientName';
          }
        } else {
          if (isPhone2) {
            phone2Error = null;
          } else {
            phoneError = null;
          }
        }
      });
    } catch (_) {
      // فحص التكرار مساعد فقط — لا يوقف الحفظ
    } finally {
      if (mounted) setState(() => _isCheckingPhone = false);
    }
  }

  // البحث في قائمة العملاء
  void _filterClients(String query) {
    setState(() {
      if (query.isEmpty) {
        filteredClientsList = clientsList;
      } else {
        filteredClientsList = clientsList.where((client) {
          final name = client['PartyName']?.toString().toLowerCase() ?? '';
          final phone = client['Phone']?.toString().toLowerCase() ?? '';
          return name.contains(query.toLowerCase()) ||
              phone.contains(query.toLowerCase());
        }).toList();
      }
    });
  }

  Future<void> _saveClient() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) {
      AppHaptics.selection();
      return;
    }

    if (phoneError != null || phone2Error != null) {
      AppHaptics.selection();
      _showErrorSnackBar('يرجى تصحيح أرقام الهاتف المكررة');
      return;
    }

    // حارس بلازور: جهة اتصال أساسية واحدة فقط
    // (قبل تشغيل مؤشر التحميل حتى لا يعلق لو رُفض الحفظ)
    if (_contacts.where((c) => c.isPrimary).length > 1) {
      AppHaptics.selection();
      _showErrorSnackBar('لا يمكن تحديد أكثر من جهة اتصال أساسية واحدة');
      return;
    }

    AppHaptics.tap();
    setState(() => _isLoading = true);

    try {
      final body = {
        'partyName': _nameController.text.trim(),
        'partyType': selectedPartyType,
        'stageId': selectedStageId,
        'contactSourceId': selectedContactSourceId,
        'parentPartyId': selectedParentPartyId,
        'jobTitle': _jobTitleController.text.trim(),
        'contactPerson': _contactPersonController.text.trim(),
        'phone': _phoneController.text.trim(),
        'phone2': _phone2Controller.text.trim(),
        'email': _emailController.text.trim(),
        'address': _addressController.text.trim(),
        'city': _cityController.text.trim(),
        'area': _areaController.text.trim(),
        'nationalId': _nationalIdController.text.trim(),
        'floorNumber': _floorNumberController.text.trim(),
        'taxNumber': _taxNumberController.text.trim(),
        'openingBalance':
            double.tryParse(_openingBalanceController.text.trim()) ?? 0,
        'balanceType': _balanceType,
        'notes': _notesController.text.trim(),
        'referralSourceId': selectedReferralSourceId,
        'referralSourceClient': selectedReferralClientId,
        'createdBy': widget.username,
        'contacts': _contacts
            .where((c) => c.nameController.text.trim().isNotEmpty)
            .map((c) => c.toJson())
            .toList(),
      };

      http.Response res;
      if (isEditing) {
        res = await http.put(
          Uri.parse(
            '$baseUrl/api/clients/${widget.existingClient!['PartyID']}',
          ),
          headers: {
            ...SessionService.instance.authHeaders,
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        );
      } else {
        res = await http.post(
          Uri.parse('$baseUrl/api/clients'),
          headers: {
            ...SessionService.instance.authHeaders,
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        );
      }

      final result = jsonDecode(res.body);

      if (!mounted) return;
      if (result['success'] == true) {
        _showSuccessDialog();
      } else {
        AppHaptics.selection();
        _showErrorSnackBar(result['message'] ?? 'فشل في الحفظ');
      }
    } catch (_) {
      if (!mounted) return;
      AppHaptics.selection();
      _showErrorSnackBar('فشل في الاتصال بالسيرفر');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _cardFill,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.all(AppRadius.xxxl),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle,
                  color: AppColors.success,
                  size: 60,
                ),
              ).animate().scale(duration: 400.ms, curve: Curves.elasticOut),
              const SizedBox(height: AppSpacing.xl),
              Text(
                isEditing ? 'تم التعديل بنجاح!' : 'تم الإضافة بنجاح!',
                style: TextStyle(
                  color: _ink,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                isEditing ? 'تم تحديث بيانات العميل' : 'تم إضافة العميل الجديد',
                style: TextStyle(color: _inkSoft, fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      },
    );

    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      Navigator.pop(context);
      Navigator.pop(context, true);
    });
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.sm),
        ),
        margin: const EdgeInsets.all(AppSpacing.lg),
      ),
    );
  }

  // ورقة اختيار العميل المُحيل — بحث بالاسم/الهاتف كما كان
  void _showClientPicker() {
    _clientSearchController.clear();
    filteredClientsList = clientsList;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Container(
            height: MediaQuery.of(sheetContext).size.height * 0.75,
            decoration: BoxDecoration(
              color: _cardFill,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(AppRadius.xxxl),
              ),
            ),
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _inkSoft.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.14),
                          borderRadius: AppRadius.all(AppRadius.sm),
                        ),
                        child: Icon(Icons.person_search, color: _goldInk),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'اختر العميل المُحيل',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: TextField(
                    controller: _clientSearchController,
                    style: TextStyle(color: _ink),
                    cursorColor: _goldInk,
                    decoration: _inputDecoration(
                      icon: Icons.search,
                      hint: 'بحث بالاسم أو الهاتف...',
                    ),
                    onChanged: (value) {
                      _filterClients(value);
                      setModalState(() {});
                    },
                  ),
                ),
                const SizedBox(height: 12),
                if (selectedReferralClientId != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: InkWell(
                      onTap: () {
                        AppHaptics.selection();
                        setState(() {
                          selectedReferralClientId = null;
                          selectedReferralClientName = null;
                        });
                        Navigator.pop(sheetContext);
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _errorInk.withValues(alpha: 0.10),
                          borderRadius: AppRadius.all(AppRadius.sm),
                          border: Border.all(
                            color: _errorInk.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.close, color: _errorInk, size: 20),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'إزالة الاختيار',
                                  style: TextStyle(
                                    color: _errorInk,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Expanded(
                  child: filteredClientsList.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'لا توجد نتائج مطابقة',
                              style: TextStyle(color: _inkSoft, fontSize: 14),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          itemCount: filteredClientsList.length,
                          itemBuilder: (itemContext, index) {
                            final client = filteredClientsList[index];
                            final isSelected =
                                client['PartyID'] == selectedReferralClientId;
                            final name = client['PartyName']?.toString() ?? '';

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppColors.gold.withValues(
                                        alpha: _isDark ? 0.22 : 0.14,
                                      )
                                    : _fieldFill,
                                borderRadius: AppRadius.all(AppRadius.lg),
                                border: Border.all(
                                  color: isSelected ? AppColors.gold : _outline,
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                leading: CircleAvatar(
                                  backgroundColor: AppColors.navy,
                                  child: Text(
                                    name.isNotEmpty ? name[0] : 'ع',
                                    style: const TextStyle(
                                      color: AppColors.goldLight,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  name,
                                  style: TextStyle(
                                    color: _ink,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  client['Phone']?.toString() ?? '',
                                  textDirection: TextDirection.ltr,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: _inkSoft,
                                    fontSize: 13,
                                  ),
                                ),
                                trailing: isSelected
                                    ? Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: AppColors.gold,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.check,
                                          color: AppColors.navy,
                                          size: 16,
                                        ),
                                      )
                                    : null,
                                onTap: () {
                                  AppHaptics.selection();
                                  setState(() {
                                    selectedReferralClientId =
                                        client['PartyID'];
                                    selectedReferralClientName =
                                        client['PartyName'];
                                  });
                                  Navigator.pop(sheetContext);
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  int _sectionIndex = 0;

  @override
  Widget build(BuildContext context) {
    _sectionIndex = 0;
    return Scaffold(
      backgroundColor: _isDark ? AppColors.navyDark : _ivory,
      resizeToAvoidBottomInset: true,
      appBar: _buildHeader(),
      bottomNavigationBar: _isLoadingData ? null : _buildBottomBar(),
      body: _isLoadingData
          ? const AppLoading()
          : Form(
              key: _formKey,
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.xl + MediaQuery.of(context).viewInsets.bottom,
                ),
                children: [
                  // بيانات المُدخل (في وضع التعديل)
                  if (isEditing) ...[
                    _buildCreatedByCard(),
                    const SizedBox(height: AppSpacing.lg),
                  ],

                  // ١ — البيانات الأساسية (ترتيب بلازور Form.razor)
                  _buildSection(
                    icon: Icons.person_outline,
                    title: 'البيانات الأساسية',
                    children: [
                      _buildModernTextField(
                        controller: _nameController,
                        label: 'اسم العميل',
                        hint: 'أدخل اسم العميل',
                        icon: Icons.person,
                        isRequired: true,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'اسم العميل مطلوب';
                          }
                          return null;
                        },
                      ),
                      _fieldPair(
                        _buildLookupField(
                          label: 'نوع الطرف',
                          icon: Icons.category_outlined,
                          isRequired: true,
                          value: selectedPartyType,
                          hint: 'اختر نوع الطرف',
                          options: partyTypes
                              .map(
                                (t) => _LookupOption(
                                  id: t['PartyTypeID'] as int?,
                                  label: t['PartyTypeName']?.toString() ?? '',
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setState(() => selectedPartyType = v ?? 1),
                        ),
                        _buildLookupField(
                          label: 'مرحلة المبيعات',
                          icon: Icons.trending_up_outlined,
                          value: selectedStageId,
                          hint: 'اختر مرحلة المبيعات',
                          options: [
                            const _LookupOption(id: null, label: 'بدون تحديد'),
                            ...salesStages.map(
                              (s) => _LookupOption(
                                id: s['StageID'] as int?,
                                label:
                                    (s['StageNameAr'] ?? s['StageName'] ?? '')
                                        .toString(),
                              ),
                            ),
                          ],
                          onChanged: (v) => setState(() => selectedStageId = v),
                        ),
                      ),
                      _fieldPair(
                        _buildLookupField(
                          label: 'مصدر التواصل',
                          icon: Icons.contact_phone_outlined,
                          value: selectedContactSourceId,
                          hint: 'اختر مصدر التواصل',
                          options: [
                            const _LookupOption(id: null, label: 'بدون تحديد'),
                            ...contactSources.map(
                              (s) => _LookupOption(
                                id: s['SourceID'] as int?,
                                label:
                                    (s['SourceNameAr'] ?? s['SourceName'] ?? '')
                                        .toString(),
                              ),
                            ),
                          ],
                          onChanged: (v) =>
                              setState(() => selectedContactSourceId = v),
                        ),
                        _buildLookupField(
                          label: 'مصدر الإحالة',
                          icon: Icons.share_outlined,
                          value: selectedReferralSourceId,
                          hint: 'اختر مصدر الإحالة',
                          options: [
                            const _LookupOption(id: null, label: 'بدون تحديد'),
                            ...referralSources.map(
                              (source) => _LookupOption(
                                id: source['ReferralSourceID'] as int?,
                                label: source['SourceName']?.toString() ?? '',
                              ),
                            ),
                          ],
                          onChanged: (value) {
                            setState(() {
                              selectedReferralSourceId = value;
                              if (value != 1) {
                                selectedReferralClientId = null;
                                selectedReferralClientName = null;
                              }
                            });
                          },
                        ),
                      ),
                      if (selectedReferralSourceId == 1)
                        _buildReferralClientSelector(),
                      _buildParentPartyPicker(),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // ٢ — التواصل
                  _buildSection(
                    icon: Icons.phone_outlined,
                    title: 'التواصل',
                    children: [
                      _fieldPair(
                        _buildModernTextField(
                          controller: _contactPersonController,
                          label: 'جهة الاتصال',
                          hint: 'اسم الشخص المسؤول',
                          icon: Icons.contact_phone_outlined,
                        ),
                        _buildModernTextField(
                          controller: _jobTitleController,
                          label: 'الوظيفة',
                          hint: 'وظيفة جهة الاتصال',
                          icon: Icons.work_outline,
                        ),
                      ),
                      _fieldPair(
                        _buildPhoneField(
                          controller: _phoneController,
                          label: 'رقم الهاتف',
                          hint: '01xxxxxxxxx',
                          error: phoneError,
                          onChanged: (value) {
                            if (value.length >= 11) {
                              _checkPhoneExists(value);
                            } else {
                              setState(() => phoneError = null);
                            }
                          },
                        ),
                        _buildPhoneField(
                          controller: _phone2Controller,
                          label: 'هاتف آخر (اختياري)',
                          hint: '01xxxxxxxxx',
                          error: phone2Error,
                          onChanged: (value) {
                            if (value.length >= 11) {
                              _checkPhoneExists(value, isPhone2: true);
                            } else {
                              setState(() => phone2Error = null);
                            }
                          },
                        ),
                      ),
                      _fieldPair(
                        _buildModernTextField(
                          controller: _emailController,
                          label: 'البريد الإلكتروني',
                          hint: 'example@email.com',
                          icon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                          ltr: true,
                        ),
                        _buildModernTextField(
                          controller: _nationalIdController,
                          label: 'الرقم القومي',
                          hint: '00000000000000',
                          icon: Icons.badge_outlined,
                          keyboardType: TextInputType.number,
                          maxLength: 14,
                          ltr: true,
                          isLast: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // ٣ — العنوان
                  _buildSection(
                    icon: Icons.location_on_outlined,
                    title: 'العنوان',
                    children: [
                      // المحافظة في نموذج بلازور هي City وتُعرض «المدينة» — لا عمود Governorate
                      _fieldPair(
                        _buildModernTextField(
                          controller: _cityController,
                          label: 'المدينة',
                          hint: 'المحافظة / المدينة',
                          icon: Icons.location_city_outlined,
                        ),
                        _buildModernTextField(
                          controller: _areaController,
                          label: 'المنطقة',
                          hint: 'المنطقة / الحي',
                          icon: Icons.place_outlined,
                        ),
                      ),
                      _buildModernTextField(
                        controller: _addressController,
                        label: 'العنوان التفصيلي',
                        hint: 'الشارع والمبنى بالتفصيل',
                        icon: Icons.home_outlined,
                        maxLines: 2,
                      ),
                      _buildModernTextField(
                        controller: _floorNumberController,
                        label: 'رقم الدور',
                        hint: 'مثال: الدور 3 شقة 5',
                        icon: Icons.apartment_outlined,
                        isLast: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // ٤ — البيانات المالية
                  _buildSection(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'البيانات المالية',
                    children: [
                      _buildBalanceTypeToggle(),
                      const SizedBox(height: AppSpacing.lg),
                      _fieldPair(
                        _buildModernTextField(
                          controller: _openingBalanceController,
                          label: 'الرصيد الافتتاحي',
                          hint: '0',
                          icon: Icons.payments_outlined,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          ltr: true,
                        ),
                        _buildModernTextField(
                          controller: _taxNumberController,
                          label: 'الرقم الضريبي',
                          hint: 'الرقم الضريبي للعميل',
                          icon: Icons.receipt_long_outlined,
                          ltr: true,
                          isLast: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // ٥ — جهات الاتصال
                  _buildSection(
                    icon: Icons.contacts_outlined,
                    title: 'جهات الاتصال',
                    children: [_buildContactsRepeater()],
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // ٦ — ملاحظات
                  _buildSection(
                    icon: Icons.notes_outlined,
                    title: 'ملاحظات',
                    children: [
                      _buildModernTextField(
                        controller: _notesController,
                        label: 'ملاحظات إضافية',
                        hint: 'أي ملاحظات عن العميل...',
                        icon: Icons.edit_note,
                        maxLines: 3,
                        isLast: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  /// هيدر كحلي متدرج مدمج — عنوان الإضافة/التعديل حسب الحالة.
  PreferredSizeWidget _buildHeader() {
    return AppBar(
      toolbarHeight: 74,
      titleSpacing: 8,
      backgroundColor: Colors.transparent,
      foregroundColor: _cream,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      flexibleSpace: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: AppGradients.identityHeader,
          ),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: 2,
            margin: const EdgeInsets.symmetric(horizontal: 28),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  AppColors.gold,
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
      ),
      leadingWidth: 64,
      leading: Padding(
        padding: const EdgeInsetsDirectional.only(start: 14),
        child: Center(
          child: IconButton(
            tooltip: 'رجوع',
            onPressed: () {
              AppHaptics.tap();
              Navigator.pop(context);
            },
            style: IconButton.styleFrom(
              fixedSize: const Size(40, 40),
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              foregroundColor: _cream,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: AppColors.gold.withValues(alpha: 0.45)),
              ),
            ),
            icon: const Icon(Icons.arrow_forward_rounded, size: 20),
          ),
        ),
      ),
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
            ),
            child: Icon(
              isEditing ? Icons.edit_outlined : Icons.person_add_outlined,
              color: AppColors.goldLight,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEditing ? 'تعديل العميل' : 'إضافة عميل',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                    color: _cream,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isEditing
                      ? 'تحديث بيانات العميل'
                      : 'الاسم مطلوب — وباقي البيانات اختيارية',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFFD8DEE9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 14),
          child: Center(
            child: IconButton(
              tooltip: isEditing ? 'حفظ التعديلات' : 'إضافة العميل',
              onPressed: (_isLoading || _isLoadingData) ? null : _saveClient,
              style: IconButton.styleFrom(
                fixedSize: const Size(40, 40),
                backgroundColor: Colors.white.withValues(alpha: 0.12),
                foregroundColor: AppColors.goldLight,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: AppColors.gold.withValues(alpha: 0.45),
                  ),
                ),
              ),
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.goldLight,
                      ),
                    )
                  : const Icon(Icons.check_rounded, size: 20),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCreatedByCard() {
    final client = widget.existingClient!;
    final createdBy = client['CreatedBy'] ?? 'غير معروف';
    final createdAt = client['CreatedAt'] ?? '';

    String formattedDate = '';
    if (createdAt.isNotEmpty) {
      try {
        final date = DateTime.parse(createdAt);
        formattedDate =
            '${date.day}/${date.month}/${date.year} - ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
      } catch (_) {
        formattedDate = createdAt;
      }
    }

    return AppCard(
      color: _cardFill,
      radius: AppRadius.lg,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.15),
              borderRadius: AppRadius.all(AppRadius.sm),
            ),
            child: Icon(Icons.info_outline, color: _goldInk, size: 24),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.person_outline, size: 16, color: _inkSoft),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'أضافه: $createdBy',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                if (formattedDate.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.access_time, size: 16, color: _inkSoft),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          formattedDate,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right,
                          style: TextStyle(color: _inkSoft, fontSize: 13),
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
    ).animate().fadeIn(duration: 400.ms).slideY(begin: -0.05, end: 0);
  }

  /// قسم أبيض منظم بدخول متدرج.
  Widget _buildSection({
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    final index = ++_sectionIndex;
    return AppCard(
          color: _cardFill,
          radius: AppRadius.xl,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _isDark
                          ? AppColors.gold.withValues(alpha: 0.16)
                          : AppColors.navy,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.55),
                      ),
                    ),
                    child: Icon(icon, size: 19, color: AppColors.goldLight),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Container(
                      height: 2,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerRight,
                          end: Alignment.centerLeft,
                          colors: [
                            AppColors.gold,
                            AppColors.gold.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              ...children,
            ],
          ),
        )
        .animate(delay: (index * 70).ms)
        .fadeIn(duration: 400.ms)
        .slideY(begin: 0.05, end: 0);
  }

  /// حقلان جنبًا إلى جنب كالصورة المعتمدة، وينفصلان عموديًا
  /// تلقائيًا عند ضيق العرض أو كبر خط إعدادات المستخدم حتى لا
  /// يحدث overflow أو اقتطاع للتسميات.
  Widget _fieldPair(Widget first, Widget second) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        if (constraints.maxWidth < 270 || scale > 1.25) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, second],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: second),
          ],
        );
      },
    );
  }

  /// تسمية فوق الحقل — مقروءة بخط الإعدادات الكبير.
  Widget _fieldLabel(String label, {bool isRequired = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: _ink,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (isRequired)
            Text(' *', style: TextStyle(color: _errorInk, fontSize: 14)),
        ],
      ),
    );
  }

  /// تنسيق موحد لكل الحقول: أيقونة كحلية وتركيز ذهبي وسطح/نص مقترنان.
  InputDecoration _inputDecoration({
    required IconData icon,
    required String hint,
    Widget? suffixIcon,
    bool hasError = false,
  }) {
    final border = OutlineInputBorder(
      borderRadius: AppRadius.all(AppRadius.md),
      borderSide: BorderSide(color: hasError ? _errorInk : _outline),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: _inkSoft.withValues(alpha: 0.8),
        fontSize: 14,
      ),
      prefixIcon: Icon(icon, color: _iconInk, size: 22),
      prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: 24),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _fieldFill,
      counterStyle: TextStyle(color: _inkSoft),
      errorStyle: TextStyle(
        color: _errorInk,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
      errorMaxLines: 3,
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(
          color: hasError ? _errorInk : AppColors.gold,
          width: 1.8,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: _errorInk, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: _errorInk, width: 1.8),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 14,
      ),
    );
  }

  Widget _buildModernTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    int maxLines = 1,
    int? maxLength,
    bool isRequired = false,
    bool ltr = false,
    bool isLast = false,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label, isRequired: isRequired),
          TextFormField(
            controller: controller,
            keyboardType: keyboardType,
            maxLines: maxLines,
            maxLength: maxLength,
            textInputAction: maxLines > 1
                ? TextInputAction.newline
                : TextInputAction.next,
            textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
            textAlign: ltr ? TextAlign.left : TextAlign.right,
            cursorColor: _goldInk,
            style: TextStyle(color: _ink, fontSize: 15),
            decoration: _inputDecoration(icon: icon, hint: hint),
            validator: validator,
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneField({
    required TextEditingController controller,
    required String label,
    required String hint,
    String? error,
    required Function(String) onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          TextFormField(
            controller: controller,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.left,
            cursorColor: _goldInk,
            style: TextStyle(color: _ink, fontSize: 15),
            decoration: _inputDecoration(
              icon: Icons.phone_outlined,
              hint: hint,
              hasError: error != null,
              suffixIcon: _isCheckingPhone
                  ? Container(
                      width: 20,
                      height: 20,
                      margin: const EdgeInsets.all(14),
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.gold,
                      ),
                    )
                  : error != null
                  ? Icon(Icons.error_outline, color: _errorInk)
                  : controller.text.length >= 11
                  ? const Icon(
                      Icons.check_circle_outline,
                      color: AppColors.success,
                    )
                  : null,
            ),
            onChanged: onChanged,
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.sm,
                right: AppSpacing.sm,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, color: _errorInk, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      error,
                      style: TextStyle(
                        color: _errorInk,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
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

  /// حقل قائمة مرجعية: يفتح ورقة اختيار بسطح/نص صريحين،
  /// وبحث داخلها لو القائمة طويلة — بلا أي تغيير في القيم أو المنطق.
  Widget _buildLookupField({
    required String label,
    required IconData icon,
    required int? value,
    required String hint,
    required List<_LookupOption> options,
    required ValueChanged<int?> onChanged,
    bool isRequired = false,
  }) {
    _LookupOption? selected;
    for (final option in options) {
      if (option.id == value) {
        selected = option;
        break;
      }
    }
    final hasValue = selected != null && selected.id != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label, isRequired: isRequired),
          InkWell(
            onTap: () async {
              AppHaptics.selection();
              final choice = await _showLookupSheet(
                title: label,
                icon: icon,
                options: options,
                selectedId: value,
              );
              if (choice == null || !mounted) return;
              AppHaptics.selection();
              onChanged(choice.id);
            },
            borderRadius: AppRadius.all(AppRadius.md),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 14,
              ),
              decoration: BoxDecoration(
                color: _fieldFill,
                borderRadius: AppRadius.all(AppRadius.md),
                border: Border.all(
                  color: hasValue
                      ? AppColors.gold.withValues(alpha: 0.65)
                      : _outline,
                ),
              ),
              child: Row(
                children: [
                  Icon(icon, color: _iconInk, size: 22),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      selected?.label ?? hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected != null ? _ink : _inkSoft,
                        fontSize: 15,
                        fontWeight: hasValue
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  Icon(Icons.keyboard_arrow_down, color: _goldInk),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// ورقة اختيار قائمة مرجعية — بحث فوري عند طول القائمة.
  /// ترجع null عند الإلغاء، واختيارًا بـ id = null عند «بدون تحديد».
  Future<_LookupOption?> _showLookupSheet({
    required String title,
    required IconData icon,
    required List<_LookupOption> options,
    required int? selectedId,
  }) {
    final searchController = TextEditingController();
    var query = '';

    return showModalBottomSheet<_LookupOption>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setModalState) {
          final filtered = query.isEmpty
              ? options
              : options
                    .where(
                      (o) =>
                          o.label.toLowerCase().contains(query.toLowerCase()),
                    )
                    .toList();
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
            ),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetContext).size.height * 0.75,
              ),
              decoration: BoxDecoration(
                color: _cardFill,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(AppRadius.xxxl),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _inkSoft.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.gold.withValues(alpha: 0.14),
                              borderRadius: AppRadius.all(AppRadius.sm),
                            ),
                            child: Icon(icon, color: _goldInk),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              title,
                              style: TextStyle(
                                color: _ink,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: TextField(
                        controller: searchController,
                        style: TextStyle(color: _ink),
                        cursorColor: _goldInk,
                        decoration: _inputDecoration(
                          icon: Icons.search,
                          hint: 'بحث في القائمة...',
                        ),
                        onChanged: (value) =>
                            setModalState(() => query = value.trim()),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: filtered.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'لا توجد نتائج مطابقة',
                                style: TextStyle(color: _inkSoft, fontSize: 14),
                                textAlign: TextAlign.center,
                              ),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                              itemCount: filtered.length,
                              itemBuilder: (itemContext, index) {
                                final option = filtered[index];
                                final isSelected = option.id == selectedId;
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.gold.withValues(
                                            alpha: _isDark ? 0.22 : 0.14,
                                          )
                                        : _fieldFill,
                                    borderRadius: AppRadius.all(AppRadius.md),
                                    border: Border.all(
                                      color: isSelected
                                          ? AppColors.gold
                                          : _outline,
                                      width: isSelected ? 2 : 1,
                                    ),
                                  ),
                                  child: ListTile(
                                    title: Text(
                                      option.label,
                                      style: TextStyle(
                                        color: option.id == null
                                            ? _inkSoft
                                            : _ink,
                                        fontWeight: isSelected
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                      ),
                                    ),
                                    trailing: isSelected
                                        ? Icon(
                                            Icons.check_circle,
                                            color: _goldInk,
                                          )
                                        : null,
                                    onTap: () =>
                                        Navigator.pop(sheetContext, option),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(
      () => Future.delayed(
        const Duration(milliseconds: 400),
        searchController.dispose,
      ),
    );
  }

  // الشركة الأم (ParentPartyId) — بحث بالاسم/الهاتف عبر /api/clients/search
  Widget _buildParentPartyPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('الشركة الأم (اختياري)'),
        if (selectedParentPartyId != null)
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: _isDark ? 0.18 : 0.12),
              borderRadius: AppRadius.all(AppRadius.md),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.55)),
            ),
            child: Row(
              children: [
                Icon(Icons.business_outlined, color: _goldInk, size: 20),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    selectedParentPartyName ?? 'طرف #$selectedParentPartyId',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _ink, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'إزالة الشركة الأم',
                  icon: Icon(Icons.close, size: 18, color: _errorInk),
                  onPressed: () {
                    AppHaptics.selection();
                    setState(() {
                      selectedParentPartyId = null;
                      selectedParentPartyName = null;
                    });
                  },
                ),
              ],
            ),
          )
        else
          TextField(
            controller: _parentSearchController,
            style: TextStyle(color: _ink, fontSize: 15),
            cursorColor: _goldInk,
            textInputAction: TextInputAction.search,
            decoration: _inputDecoration(
              icon: Icons.search,
              hint: 'ابحث بالاسم أو الهاتف...',
            ),
            onChanged: (q) async {
              if (q.trim().length < 2) {
                setState(() => parentResults = []);
                return;
              }
              try {
                final res = await http.get(
                  Uri.parse(
                    '$baseUrl/api/clients/search?q=${Uri.encodeQueryComponent(q.trim())}',
                  ),
                  headers: SessionService.instance.authHeaders,
                );
                if (res.statusCode == 200 && mounted) {
                  setState(() => parentResults = jsonDecode(res.body));
                }
              } catch (_) {}
            },
          ),
        ...parentResults
            .take(5)
            .map(
              (c) => Container(
                margin: const EdgeInsets.only(top: 8),
                decoration: BoxDecoration(
                  color: _fieldFill,
                  borderRadius: AppRadius.all(AppRadius.md),
                  border: Border.all(color: _outline),
                ),
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.business_outlined,
                    size: 20,
                    color: _iconInk,
                  ),
                  title: Text(
                    c['PartyName']?.toString() ?? '',
                    style: TextStyle(color: _ink, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${c['Phone'] ?? ''}',
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    style: TextStyle(color: _inkSoft, fontSize: 12),
                  ),
                  onTap: () {
                    AppHaptics.selection();
                    setState(() {
                      selectedParentPartyId = c['PartyID'];
                      selectedParentPartyName = c['PartyName'];
                      parentResults = [];
                      _parentSearchController.clear();
                    });
                  },
                ),
              ),
            ),
      ],
    );
  }

  // مفتاح نوع الرصيد كما في بلازور: مدين (D) / دائن (C)
  Widget _buildBalanceTypeToggle() {
    Widget option(String value, String label, IconData icon) {
      final selected = _balanceType == value;
      return Expanded(
        child: InkWell(
          onTap: () {
            AppHaptics.selection();
            setState(() => _balanceType = value);
          },
          borderRadius: AppRadius.all(AppRadius.md),
          child: Container(
            padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.md,
              horizontal: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.gold.withValues(alpha: _isDark ? 0.22 : 0.15)
                  : _fieldFill,
              borderRadius: AppRadius.all(AppRadius.md),
              border: Border.all(
                color: selected ? AppColors.gold : _outline,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: selected ? _goldInk : _inkSoft),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: selected ? _ink : _inkSoft,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('نوع الرصيد الافتتاحي'),
        Row(
          children: [
            option('D', 'مدين', Icons.arrow_upward_rounded),
            const SizedBox(width: AppSpacing.md),
            option('C', 'دائن', Icons.arrow_downward_rounded),
          ],
        ),
      ],
    );
  }

  // مكرّر جهات الاتصال: اسم/هاتف/بريد/وظيفة/أساسية + إضافة وحذف —
  // تحديد أساسيتين معًا يُرفض عند الحفظ (حارس في _saveClient)
  Widget _buildContactsRepeater() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ..._contacts.asMap().entries.map((entry) {
          final index = entry.key;
          final row = entry.value;
          return Container(
            margin: const EdgeInsets.only(bottom: AppSpacing.lg),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: _isDark ? _darkSurface : _ivory,
              borderRadius: AppRadius.all(AppRadius.md),
              border: Border.all(color: _outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'جهة اتصال ${index + 1}',
                        style: TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (row.isPrimary)
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'أساسية',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'حذف جهة الاتصال',
                      icon: Icon(
                        Icons.delete_outline,
                        size: 20,
                        color: _errorInk,
                      ),
                      onPressed: () {
                        AppHaptics.selection();
                        setState(() {
                          row.dispose();
                          _contacts.removeAt(index);
                        });
                      },
                    ),
                  ],
                ),
                _fieldPair(
                  _buildModernTextField(
                    controller: row.nameController,
                    label: 'الاسم',
                    hint: 'اسم جهة الاتصال',
                    icon: Icons.person_outline,
                  ),
                  _buildModernTextField(
                    controller: row.phoneController,
                    label: 'الهاتف',
                    hint: '01xxxxxxxxx',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    ltr: true,
                  ),
                ),
                _fieldPair(
                  _buildModernTextField(
                    controller: row.emailController,
                    label: 'البريد الإلكتروني',
                    hint: 'example@email.com',
                    icon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                    ltr: true,
                  ),
                  _buildModernTextField(
                    controller: row.jobTitleController,
                    label: 'الوظيفة',
                    hint: 'وظيفة جهة الاتصال',
                    icon: Icons.work_outline,
                    isLast: true,
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'جهة اتصال أساسية',
                    style: TextStyle(color: _ink, fontSize: 13),
                  ),
                  value: row.isPrimary,
                  activeThumbColor: AppColors.gold,
                  activeTrackColor: AppColors.gold.withValues(alpha: 0.45),
                  inactiveThumbColor: _inkSoft,
                  inactiveTrackColor: _outline,
                  onChanged: (v) {
                    AppHaptics.selection();
                    setState(() => row.isPrimary = v);
                  },
                ),
              ],
            ),
          );
        }),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () {
              AppHaptics.selection();
              setState(() => _contacts.add(_PartyContactRow()));
            },
            icon: const Icon(Icons.add, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'إضافة جهة اتصال',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: _goldInk,
              side: BorderSide(color: AppColors.gold.withValues(alpha: 0.65)),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.all(AppRadius.md),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReferralClientSelector() {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel('العميل المُحيل'),
          InkWell(
            onTap: () {
              AppHaptics.selection();
              _showClientPicker();
            },
            borderRadius: AppRadius.all(AppRadius.md),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: _fieldFill,
                borderRadius: AppRadius.all(AppRadius.md),
                border: Border.all(
                  color: selectedReferralClientId != null
                      ? AppColors.gold.withValues(alpha: 0.65)
                      : _outline,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.person_search_outlined,
                    color: selectedReferralClientId != null
                        ? _goldInk
                        : _iconInk,
                    size: 22,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      selectedReferralClientName ?? 'اضغط لاختيار العميل',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selectedReferralClientName != null
                            ? _ink
                            : _inkSoft,
                        fontSize: 15,
                        fontWeight: selectedReferralClientName != null
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  Icon(
                    selectedReferralClientId != null
                        ? Icons.check_circle
                        : Icons.arrow_forward_ios,
                    color: selectedReferralClientId != null
                        ? _goldInk
                        : _inkSoft,
                    size: selectedReferralClientId != null ? 22 : 16,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// شريط حفظ/إلغاء ثابت — يبقى فوق الكيبورد مع resizeToAvoidBottomInset.
  Widget _buildBottomBar() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: _isDark ? AppColors.navyDark : _ivory,
          border: Border(
            top: BorderSide(color: AppColors.gold.withValues(alpha: 0.35)),
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: _isDark ? 0.35 : 0.10),
              blurRadius: 14,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _isLoading ? null : _saveClient,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: AppColors.goldLight,
                    disabledBackgroundColor: AppColors.navy.withValues(
                      alpha: 0.75,
                    ),
                    disabledForegroundColor: AppColors.goldLight,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.gold),
                    ),
                  ),
                  icon: _isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.goldLight,
                          ),
                        )
                      : Icon(
                          isEditing
                              ? Icons.save_outlined
                              : Icons.person_add_outlined,
                          size: 20,
                        ),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _isLoading
                          ? 'جاري الحفظ...'
                          : isEditing
                          ? 'حفظ التعديلات'
                          : 'إضافة العميل',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 52,
                child: OutlinedButton(
                  onPressed: _isLoading
                      ? null
                      : () {
                          AppHaptics.selection();
                          Navigator.pop(context);
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _isDark
                        ? AppColors.goldLight
                        : AppColors.navy,
                    side: BorderSide(
                      color: _isDark
                          ? AppColors.gold.withValues(alpha: 0.5)
                          : AppColors.navy.withValues(alpha: 0.35),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'إلغاء',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// خيار واحد في قائمة مرجعية (id = null يعني «بدون تحديد»).
class _LookupOption {
  final int? id;
  final String label;

  const _LookupOption({required this.id, required this.label});
}

// صف جهة اتصال واحدة في مكرّر جهات الاتصال (PartyContacts في بلازور)
class _PartyContactRow {
  int? contactId;
  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final emailController = TextEditingController();
  final jobTitleController = TextEditingController();
  bool isPrimary = false;

  _PartyContactRow();

  factory _PartyContactRow.fromJson(Map<String, dynamic> json) {
    final row = _PartyContactRow();
    row.contactId = json['ContactId'] != null
        ? int.tryParse(json['ContactId'].toString())
        : null;
    row.nameController.text = json['ContactName']?.toString() ?? '';
    row.phoneController.text = json['Phone']?.toString() ?? '';
    row.emailController.text = json['Email']?.toString() ?? '';
    row.jobTitleController.text = json['JobTitle']?.toString() ?? '';
    row.isPrimary = json['IsPrimary'] == true || json['IsPrimary'] == 1;
    return row;
  }

  Map<String, dynamic> toJson() => {
    'contactId': contactId,
    'contactName': nameController.text.trim(),
    'phone': phoneController.text.trim(),
    'email': emailController.text.trim(),
    'jobTitle': jobTitleController.text.trim(),
    'isPrimary': isPrimary,
    'isActive': true,
  };

  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    emailController.dispose();
    jobTitleController.dispose();
  }
}
