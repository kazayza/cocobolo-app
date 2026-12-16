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
