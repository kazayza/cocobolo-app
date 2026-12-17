import 'package:flutter/material.dart';

/// ═══════════════════════════════════════════════════════════
///  هوية الألوان المعتمدة: «الكلاسي الهادئ» (قرار المالك 2026-12-02)
///  فخامة هادئة: الكحلي العميق هيكلًا، والذهبي خطًّا شعريًا ولمسة —
///  لا ملء سطح؛ عنصر واحد فقط في الشاشة يمتلئ بالذهبي (الإجراء
///  الرئيس). الأسعار بالذهبي (الغامق نهارًا والشمبين ليلًا)،
///  والأحمر محفوظ للخطأ والعروض فقط.
/// ═══════════════════════════════════════════════════════════
class AppColors {
  // ===================================
  // 🎨 ألوان الهوية (الأساسية)
  // ===================================
  /// الذهبي الشمبين — نصوص وحدود وشارات مفرّغة فوق الداكن، وملء
  /// الإجراء الرئيس وحده
  static const Color gold = Color(0xFFE3C878);

  /// شمبين أفتح — طرف تدرّج الزر الذهبي ولمسات فوق الداكن
  static const Color goldLight = Color(0xFFF2DFA6);

  /// الذهبي الغامق — نصوص وشارات ذهبية فوق الأسطح الفاتحة
  static const Color goldDark = Color(0xFF85600F);

  /// حبر الهوية — النص الأساسي نهارًا وهيكل الترويسات
  static const Color navy = Color(0xFF14243C);

  /// طرف تدرّج الترويسة الفاتح (نهاية تدرّج #081426 ← #16293F)
  static const Color navyLight = Color(0xFF16293F);

  /// كحلي منتصف الليل — خلفية الوضع الليلي وبداية تدرّج الترويسة
  static const Color navyDark = Color(0xFF081426);

  // ===================================
  // 🌙 Dark Theme Colors
  // ===================================
  static const Color darkBackground = Color(0xFF0A1B31); // رُفعت درجة: كانت #060F1E شبه سوداء
  static const Color darkSurface = Color(0xFF0D1B30);
  static const Color darkCard = Color(0xFF14263F);
  static const Color darkText = Color(0xFFF5F1E6);
  static const Color darkTextSecondary = Color(0xFFB4C2D8);
  static const Color darkTextHint = Color(0xFF8197B0);
  static const Color darkDivider = Color(0xFF2B456A);
  static const Color darkInputFill = Color(0xFF14263F);

  // ===================================
  // ☀️ Light Theme Colors
  // ===================================
  static const Color lightBackground = Color(0xFFF8F2E4);
  static const Color lightSurface = Colors.white;
  static const Color lightCard = Colors.white;
  static const Color lightText = Color(0xFF0E1C33);
  static const Color lightTextSecondary = Color(0xFF4F493C);
  static const Color lightTextHint = Color(0xFF756C5B);
  static const Color lightDivider = Color(0xFFE6D9B8);
  static const Color lightInputFill = Color(0xFFF3EDDD);

  // ===================================
  // 🎯 Helper Methods
  // ===================================
  static Color background(bool isDark) =>
      isDark ? darkBackground : lightBackground;

  static Color surface(bool isDark) => isDark ? darkSurface : lightSurface;

  static Color card(bool isDark) => isDark ? darkCard : lightCard;

  static Color text(bool isDark) => isDark ? darkText : lightText;

  static Color textSecondary(bool isDark) =>
      isDark ? darkTextSecondary : lightTextSecondary;

  static Color textHint(bool isDark) => isDark ? darkTextHint : lightTextHint;

  static Color divider(bool isDark) => isDark ? darkDivider : lightDivider;

  static Color inputFill(bool isDark) =>
      isDark ? darkInputFill : lightInputFill;

  /// حدّ البطاقة الشعري بهوية «الكلاسي الهادئ»: ذهبي بشفافية ~35%
  /// ليلًا، وبيج ذهبي خفيف نهارًا — الحدّ جزء من الهوية لا زخرفة.
  static Color cardBorder(bool isDark) =>
      isDark ? const Color(0x59E3C878) : lightDivider;

  /// لون السعر بالذهبي دائمًا: الشمبين فوق الداكن والغامق فوق الفاتح
  /// (الأحمر محفوظ للخطأ والعروض فقط بقرار الهوية).
  static Color price(bool isDark) => isDark ? gold : goldDark;

  // ===================================
  // 🚦 ألوان الحالات (Semantic Status Colors)
  // ===================================
  static const Color success = Color(0xFF2E7D5B);
  static const Color successLight = Color(0xFF4E9B77);
  static const Color error = Color(0xFFB3402A);
  static const Color errorLight = Color(0xFFD96A52);
  static const Color warning = Color(0xFFC77F1A);
  static const Color warningLight = Color(0xFFE09E3A);
  static const Color info = Color(0xFF3D6E9E);
  static const Color infoLight = Color(0xFF6B97BC);
  static const Color neutral = Color(0xFF71695A);
  static const Color neutralLight = Color(0xFFA8A091);

  // ===================================
  // 💬 ألوان العلامات الخارجية (Brand)
  // ===================================
  /// أخضر واتساب الرسمي — لون علامة خارجية لا لون حالة،
  /// يُستخدم حصرًا مع شعار واتساب (FontAwesomeIcons.whatsapp)
  static const Color whatsapp = Color(0xFF25D366);

  // ===================================
  // 🏅 أوسمة الترتيب (Leaderboard Medals)
  // ===================================
  /// الميدالية الفضية — المركز الثاني (الذهبي = [gold] الهوية)
  static const Color medalSilver = Color(0xFFC0C0C0);

  /// الميدالية البرونزية — المركز الثالث
  static const Color medalBronze = Color(0xFFCD7F32);

  // ===================================
  // 🌟 Premium Dark/Light Layer
  // ===================================
  static const Color premiumBackgroundDark = Color(0xFF0A1B31);
  static const Color premiumBackgroundLight = Color(0xFFF8F2E4);
  static const Color premiumSurfaceDark = Color(0xFF0D1B30);
  static const Color premiumSurfaceLight = Color(0xFFFFFFFF);
  static const Color premiumStrokeDark = Color(0x59E3C878);
  static const Color premiumStrokeLight = Color(0xFFE5D9BE);
  static const Color premiumGlow = Color(0x1AE3C878);

  static Color primary(bool isDark) => gold;

  static Color primaryDark(bool isDark) => isDark ? gold : navy;

  // Helper methods for premium colors

  static Color premiumBackground(bool isDark) =>
      isDark ? premiumBackgroundDark : premiumBackgroundLight;

  static Color premiumSurface(bool isDark) =>
      isDark ? premiumSurfaceDark : premiumSurfaceLight;

  static Color premiumStroke(bool isDark) =>
      isDark ? premiumStrokeDark : premiumStrokeLight;

  // ===================================
  // 🎨 Gradient للـ Login
  // ===================================
  static List<Color> loginGradient(bool isDark) {
    if (isDark) {
      return [
        navyDark,
        navy,
        navyDark,
      ];
    } else {
      return [
        navy.withValues(alpha: 0.06),
        navy.withValues(alpha: 0.03),
        navy.withValues(alpha: 0.06),
      ];
    }
  }

  // ===================================
  // 🎨 Gradient للزرار
  // ===================================
  static List<Color> buttonGradient(bool isDark) {
    if (isDark) {
      return [gold, goldLight];
    } else {
      return [navy, navyLight];
    }
  }

  // ===================================
  // 🏛️ هوية «الكلاسي الهادئ» — التصميم المعتمد للرئيسية والدرج
  // لوحة v2 المعتمدة من المالك 2026-12-06: كريمي أدفأ، كحلي
  // أعمق بطبقات أوضح ليلًا، وذهبي بتدرّج، وألوان حالات أفتح ليلًا
  // للقراءة فوق الداكن.
  // ===================================
  static const Color classicLightBg = Color(0xFFF8F2E4);
  static const Color classicLightCard = Color(0xFFFFFFFF);
  static const Color classicLightBorder = Color(0xFFE6D9B8);
  static const Color classicLightInner = Color(0xFFF3EDDD);
  static const Color classicInk = Color(0xFF0E1C33);
  static const Color classicGoldDeep = Color(0xFF85600F);
  // سُلّم داكن مرفوع درجة واحدة بقرار المالك («الليلي غامق أوي»):
  // الخلفية كانت شبه سوداء #060F1E فابتلعت البطاقات؛ القيم الجديدة
  // تبقي الهوية الكحلية وتفصل الطبقات بوضوح يُقرأ.
  static const Color classicDarkBg = Color(0xFF0A1B31);
  static const Color classicDarkCard = Color(0xFF1B3050);
  static const Color classicDarkInner = Color(0xFF243A5E);
  static const Color classicDarkDivider = Color(0xFF38537E);
  static const Color classicDarkText2 = Color(0xFFB4C2D8);
  static const Color classicDarkHint = Color(0xFF8197B0);
  static const Color classicLightHint = Color(0xFF756C5B);
  static const Color classicGoldChampagne = Color(0xFFE3C878);

  /// ألوان الحالات نهارًا (الأصلية) وليلًا (أفتح للقراءة فوق الداكن)
  static const Color _successDay = Color(0xFF2E7D5B);
  static const Color _successNight = Color(0xFF4E9B77);
  static const Color _warningDay = Color(0xFFC77F1A);
  static const Color _warningNight = Color(0xFFE09E3A);
  static const Color _errorDay = Color(0xFFB3402A);
  static const Color _errorNight = Color(0xFFD96A52);
  static const Color _infoDay = Color(0xFF3D6E9E);
  static const Color _infoNight = Color(0xFF6B97BC);

  static Color classicSuccess(bool isDark) =>
      isDark ? _successNight : _successDay;

  static Color classicWarning(bool isDark) =>
      isDark ? _warningNight : _warningDay;

  static Color classicError(bool isDark) => isDark ? _errorNight : _errorDay;

  static Color classicInfo(bool isDark) => isDark ? _infoNight : _infoDay;

  static Color classicBg(bool isDark) =>
      isDark ? classicDarkBg : classicLightBg;

  static Color classicCard(bool isDark) =>
      isDark ? classicDarkCard : classicLightCard;

  static Color classicInner(bool isDark) =>
      isDark ? classicDarkInner : classicLightInner;

  /// حد البطاقة: بيج في الفاتح، ذهبي شفاف ~35% في الداكن
  static Color classicBorder(bool isDark) =>
      isDark ? classicGoldChampagne.withValues(alpha: 0.35) : classicLightBorder;

  static Color classicText(bool isDark) =>
      isDark ? const Color(0xFFF5F1E6) : classicInk;

  static Color classicText2(bool isDark) =>
      isDark ? classicDarkText2 : const Color(0xFF4F493C);

  static Color classicHint(bool isDark) =>
      isDark ? classicDarkHint : classicLightHint;

  /// الذهبي النصي: شامبين في الداكن، عميق في الفاتح
  static Color classicGold(bool isDark) =>
      isDark ? classicGoldChampagne : classicGoldDeep;

  /// تدرّج الذهبي المعتمد (v2): للإجراء الرئيس والأرقام الكبيرة
  static List<Color> classicGoldGradient(bool isDark) => isDark
      ? const [Color(0xFFF2DFA6), Color(0xFFC9A24D)]
      : const [Color(0xFFE8CF86), Color(0xFFB98F33)];
}

/// ═══════════════════════════════════════════════════════════
///  لوحة الرسوم البيانية الموحدة — المصدر الوحيد لألوان البيانات.
///  بديل عن الـ324 لونًا الصلبة المتناثرة في ملفات reports وattendance.
///  المقترح: `AppCharts.series(i, isDark: isDark)` لكل مؤشر i.
/// ═══════════════════════════════════════════════════════════
class AppCharts {
  AppCharts._();

  /// ترتيب ثابت: أزرق ← ذهبي ← أخضر ← برتقالي ← بنفسجي ← أحمر ← فيروزي ← محايد
  static const List<Color> palette = [
    Color(0xFF3D6E9E), // بيانات أساسية — info
    Color(0xFFC9A24D), // ذهبي الهوية
    Color(0xFF2E7D5B), // نمو/إيجابي — success
    Color(0xFFC77F1A), // تنبيه/سلبي جزئي — warning
    Color(0xFF9C27B0), // ترتيب خامس
    Color(0xFFB3402A), // بيانات سلبية — error
    Color(0xFF3D8B8B), // فيروزي محايد
    Color(0xFF71695A), // رمادي دافئ — neutral
  ];

  /// لون المؤشر i (يدور على اللوحة) — أفتح قليلًا في الوضع الليلي
  /// ليُقرأ فوق الأسطح الكحلية الداكنة.
  static Color series(int index, {bool isDark = false}) {
    final base = palette[index % palette.length];
    if (!isDark) return base;
    return Color.lerp(base, Colors.white, 0.18) ?? base;
  }
}

/// لوحة الألوان المساعدة (Palette) — المرجع الوحيد لكل الألوان التي كانت مكتوبة
/// يدويًا في الشاشات. القيم كما هي تمامًا (بدون أي تغيير بصري) — أي توحيد أو
/// إعادة تسمية لاحقة يتم من هنا فقط فتنعكس على كل الشاشات.
class AppPalette {
  AppPalette._();

  // ===== أحمر / وردي / بنفسجي =====
  static const Color red200 = Color(0xFFFF8A80);
  static const Color red400 = Color(0xFFEF5350);
  static const Color red500 = Color(0xFFF44336);
  static const Color red600 = Color(0xFFE53935);
  static const Color red600Tw = Color(0xFFDC2626); // Tailwind red-600
  static const Color pink300 = Color(0xFFF472B6);
  static const Color pink400 = Color(0xFFEC407A);
  static const Color pink500 = Color(0xFFE91E63);
  static const Color pinkV = Color(0xFFEC4899);
  static const Color purple200 = Color(0xFFCE93D8);
  static const Color purple400 = Color(0xFFAB47BC);
  static const Color purple500 = Color(0xFF9C27B0); // هوية طلبات التعديل
  static const Color purple600 = Color(0xFF8E24AA);
  static const Color deepPurple400 = Color(0xFF7E57C2);
  static const Color violet500 = Color(0xFF8B5CF6); // Tailwind violet-500
  static const Color violet600 = Color(0xFF7C3AED); // Tailwind violet-600
  static const Color violetA200 = Color(0xFF7C4DFF);
  static const Color violetV = Color(0xFF7C5CFC);

  // ===== برتقالي / أصفر =====
  static const Color orange400 = Color(0xFFFFA726);
  static const Color orange500 = Color(0xFFFF9800);
  static const Color deepOrange200 = Color(0xFFFFAB91);
  static const Color deepOrange400 = Color(0xFFFF7043);
  static const Color deepOrange500 = Color(0xFFFF5722);
  static const Color deepOrange700 = Color(0xFFF4511E);
  static const Color amber400 = Color(0xFFFFCA28);
  static const Color amber700 = Color(0xFFFFA000);
  static const Color amber700Tw = Color(0xFFB45309); // Tailwind amber-700

  // ===== أخضر / فيروزي =====
  static const Color green200 = Color(0xFFA5D6A7);
  static const Color green300 = Color(0xFF81C784);
  static const Color green400 = Color(0xFF66BB6A);
  static const Color green500 = Color(0xFF4CAF50);
  static const Color green600 = Color(0xFF43A047);
  static const Color green600Tw = Color(0xFF16A34A); // Tailwind green-600
  static const Color lightGreen600 = Color(0xFF8BC34A);
  static const Color emerald300 = Color(0xFF6EE7B7);
  static const Color emerald500 = Color(0xFF10B981);
  static const Color emerald600 = Color(0xFF059669);
  static const Color teal400 = Color(0xFF26A69A);
  static const Color cyan300 = Color(0xFF4DD0E1);
  static const Color cyan400 = Color(0xFF26C6DA);
  static const Color cyan500 = Color(0xFF00BCD4);
  static const Color cyan600 = Color(0xFF00ACC1);

  // ===== أزرق / نيلي / سليت =====
  static const Color blue300 = Color(0xFF93C5FD);
  static const Color blue400 = Color(0xFF42A5F5);
  static const Color blue500 = Color(0xFF2196F3);
  static const Color blue500Tw = Color(0xFF3B82F6); // Tailwind blue-500
  static const Color blue600Tw = Color(0xFF2563EB); // Tailwind blue-600
  static const Color sky500 = Color(0xFF0EA5E9);
  static const Color indigo400 = Color(0xFF5C6BC0);
  static const Color indigo500 = Color(0xFF3F51B5);
  static const Color indigoDeep = Color(0xFF454E99);
  static const Color blueGrey400 = Color(0xFF78909C);
  static const Color blueGrey500 = Color(0xFF607D8B);
  static const Color steel300 = Color(0xFFA9BAD2);
  static const Color blue50b = Color(0xFFF0F7FF);
  static const Color slate50 = Color(0xFFF8FAFC);
  static const Color slate50b = Color(0xFFF6F8FA);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate600 = Color(0xFF475569);
  static const Color slate800 = Color(0xFF1E293B);
  static const Color slate900 = Color(0xFF0F172A);

  // ===== بني / ذهبي =====
  static const Color brown400 = Color(0xFF8D6E63);
  static const Color brown500 = Color(0xFF795548);
  static const Color goldMetal = Color(0xFFC9A24D);
  static const Color goldSand = Color(0xFFDBBF74);

  // ===== كحلي (تدرجات داكنة) =====
  static const Color navyInk = Color(0xFF0B1120);
  static const Color navyCard = Color(0xFF111C2D);
  static const Color navyMid = Color(0xFF1E3A5F);
  static const Color navyMid2 = Color(0xFF244E78);
  static const Color navyDeep = Color(0xFF2C4E77);

  // ===== محايدات وطبقات بيضاء =====
  static const Color ink900 = Color(0xFF1A1A1A);
  static const Color ink950 = Color(0xFF0F0F0F);
  static const Color grey50 = Color(0xFFFAFAFA);
  static const Color cream = Color(0xFFFAF6E8);
  static const Color creamLight = Color(0xFFFBF8F1);
  static const Color white40 = Color(0x66FFFFFF);
  static const Color white70 = Color(0xB3FFFFFF);

  // ===== ألوان مسطحة لمنتقي الألوان (lookup) =====
  static const Color flatBlue = Color(0xFF3498DB);
  static const Color flatGreen = Color(0xFF2ECC71);
  static const Color flatYellow = Color(0xFFF1C40F);
  static const Color flatOrange = Color(0xFFE67E22);
  static const Color flatRed = Color(0xFFE74C3C);
  static const Color flatPurple = Color(0xFF9B59B6);
  static const Color flatTurquoise = Color(0xFF1ABC9C);
  static const Color flatNavy = Color(0xFF34495E);
}

/// ألوان العلامات التجارية (سوشيال) — مخططات المصادر وأيقونات التواصل.
class AppBrand {
  AppBrand._();

  static const Color facebook = Color(0xFF1877F2);
  static const Color instagram = Color(0xFFE1306C);
  static const Color instagramAlt = Color(0xFFE4405F); // بديل لأيقونات إنستجرام
  static const Color google = Color(0xFFDB4437);
  static const Color youtube = Color(0xFFFF0000);
  static const Color linkedin = Color(0xFF0077B5);
}
