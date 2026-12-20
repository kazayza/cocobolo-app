import 'package:flutter/material.dart';

import '../../../services/app_colors.dart';
import '../../../services/theme_service.dart';

import '../models/home_dashboard_config.dart';

/// Single source of truth for accent colors per dashboard card type.
/// ألوان الوحدات موحّدة على هوية الكحلي والذهبي المحدود (قرار 2026-12-20)
/// بدرجات هادئة منهما بدل الألوان الملونة السابقة.
/// ألوان العلامة التجارية نفسها تُقرأ من [AppColors] — تعريف واحد فقط.
class HomeAccent {
  HomeAccent._();

  // ── ألوان العلامة التجارية (من AppColors — الهوية الرسمية) ──
  static const Color gold = AppColors.gold;
  static const Color goldLight = AppColors.goldLight;
  static const Color goldDark = AppColors.goldDark;
  static const Color navy = AppColors.navy;
  static const Color navyLight = AppColors.navyLight;
  static const Color navyDark = AppColors.navyDark;

  // ── ألوان التمييز حسب الوحدة ──────────────────────────
  static const Color indigo = AppColors.navy;
  static const Color amber = AppColors.goldDark;
  static const Color purple = AppColors.navyLight;
  static const Color teal = AppColors.gold;
  static const Color orange = AppColors.goldDark;
  static const Color pink = AppColors.navyLight;
  static const Color red = AppColors.error;
  static const Color cyan = AppColors.navy;
  static const Color blueGrey = AppColors.lightTextSecondary;
  static const Color green = AppColors.success;

  /// اللون المميز لنوع البطاقة
  static Color of(HomeDashboardCardType type) {
    switch (type) {
      case HomeDashboardCardType.clients:
        return indigo;
      case HomeDashboardCardType.leads:
        return amber;
      case HomeDashboardCardType.opportunities:
        return purple;
      case HomeDashboardCardType.crm:
        return indigo;
      case HomeDashboardCardType.pipeline:
        return teal;
      case HomeDashboardCardType.inventory:
        return orange;
      case HomeDashboardCardType.priceRequests:
        return pink;
      case HomeDashboardCardType.expenses:
        return red;
      case HomeDashboardCardType.employees:
        return purple;
      case HomeDashboardCardType.tasks:
        return cyan;
    }
  }

  /// لون خلفية البطاقة مع تدرج خفيف من اللون المميز
  static Color tintedSurface(BuildContext context, Color accent) {
    final theme = Theme.of(context);
    return Color.alphaBlend(
      accent.withValues(alpha: 0.10),
      theme.colorScheme.surface,
    );
  }

  /// لون خلفية أيقونة (تدرج أقوى)
  static Color tintedContainer(BuildContext context, Color accent) {
    final theme = Theme.of(context);
    return Color.alphaBlend(
      accent.withValues(alpha: 0.16),
      theme.colorScheme.surface,
    );
  }

  /// لون إطار البطاقة
  static Color border(BuildContext context, Color accent) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return accent.withValues(alpha: isDark ? 0.35 : 0.22);
  }

  /// تدرج ثنائي (للأيقونات) — من اللون إلى درجة أغمق
  static List<Color> gradient(Color accent) {
    return [accent, Color.lerp(accent, Colors.black, 0.22)!];
  }

  /// اللون المميز الحالي — الذهبي المعتمد من إعدادات الثيم
  static Color get accent => ThemeService().accentColor;
}
