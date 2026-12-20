import 'package:flutter/services.dart';

/// اهتزاز لمس محسوس وموحد في التطبيق.
///
/// على أندرويد كل مسارات Flutter تمر بـ View.performHapticFeedback
/// وتحترم إعداد «اهتزاز اللمس» في النظام؛ إن كان مغلقًا فلن يهتز
/// الهاتف مهما كان الكود. نستخدم أقوى نبضة قياسية للضغطات
/// (heavyImpact = CONTEXT_CLICK) ومتوسطة للاختيارات، لأن
/// mediumImpact/selectionClick أضعف من أن تُحس على أجهزة سامسونج.
abstract final class AppHaptics {
  /// ضغطة زر/إجراء/تنقل.
  static void tap() => HapticFeedback.heavyImpact();

  /// تبديل أو اختيار قيمة.
  static void selection() => HapticFeedback.mediumImpact();
}
