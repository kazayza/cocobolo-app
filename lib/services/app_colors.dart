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
  static const Color goldDark = Color(0xFF9A7420);

  /// حبر الهوية — النص الأساسي نهارًا وهيكل الترويسات
  static const Color navy = Color(0xFF14243C);

  /// طرف تدرّج الترويسة الفاتح (نهاية تدرّج #081426 ← #16293F)
  static const Color navyLight = Color(0xFF16293F);

  /// كحلي منتصف الليل — خلفية الوضع الليلي وبداية تدرّج الترويسة
  static const Color navyDark = Color(0xFF081426);

  // ===================================
  // 🌙 Dark Theme Colors
  // ===================================
  static const Color darkBackground = Color(0xFF081426);
  static const Color darkSurface = Color(0xFF11233A);
  static const Color darkCard = Color(0xFF182C47);
  static const Color darkText = Colors.white;
  static const Color darkTextSecondary = Color(0xFFA9BAD2);
  static const Color darkTextHint = Color(0xFF6C8299);
  static const Color darkDivider = Color(0xFF182C47);
  static const Color darkInputFill = Color(0xFF182C47);

  // ===================================
  // ☀️ Light Theme Colors
  // ===================================
  static const Color lightBackground = Color(0xFFFAF6ED);
  static const Color lightSurface = Colors.white;
  static const Color lightCard = Colors.white;
  static const Color lightText = Color(0xFF14243C);
  static const Color lightTextSecondary = Color(0xFF5C564A);
  static const Color lightTextHint = Color(0xFF9A917E);
  static const Color lightDivider = Color(0xFFE5D9BE);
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
  // 🌟 Premium Dark/Light Layer
  // ===================================
  static const Color premiumBackgroundDark = Color(0xFF081426);
  static const Color premiumBackgroundLight = Color(0xFFFAF6ED);
  static const Color premiumSurfaceDark = Color(0xFF11233A);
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
  // ===================================
  static const Color classicLightBg = Color(0xFFFAF6ED);
  static const Color classicLightCard = Color(0xFFFFFFFF);
  static const Color classicLightBorder = Color(0xFFE5D9BE);
  static const Color classicLightInner = Color(0xFFF3EDDD);
  static const Color classicInk = Color(0xFF14243C);
  static const Color classicGoldDeep = Color(0xFF9A7420);
  static const Color classicDarkBg = Color(0xFF081426);
  static const Color classicDarkCard = Color(0xFF11233A);
  static const Color classicDarkInner = Color(0xFF182C47);
  static const Color classicDarkText2 = Color(0xFFA9BAD2);
  static const Color classicGoldChampagne = Color(0xFFE3C878);
  static const Color classicSuccess = Color(0xFF2E7D5B);
  static const Color classicWarning = Color(0xFFC77F1A);
  static const Color classicError = Color(0xFFB3402A);
  static const Color classicInfo = Color(0xFF3D6E9E);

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
      isDark ? Colors.white : classicInk;

  static Color classicText2(bool isDark) =>
      isDark ? classicDarkText2 : const Color(0xFF5A6B85);

  /// الذهبي النصي: شامبين في الداكن، عميق في الفاتح
  static Color classicGold(bool isDark) =>
      isDark ? classicGoldChampagne : classicGoldDeep;
}
