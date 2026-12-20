import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// اهتزاز لمس محسوس وموحد في التطبيق، بمفتاح في الإعدادات.
///
/// أحمد على سامسونج ومفعّل اهتزاز اللمس في النظام ومع ذلك لم يحس
/// بنبضات performHapticFeedback (heavyImpact = CONTEXT_CLICK)، فالضغطات
/// الأساسية تستخدم HapticFeedback.vibrate() التي تهز بمحرك الاهتزاز
/// مباشرة (إذن VIBRATE موجود في المانيفست) وهي أقوى محسوسًا، بينما
/// الاختيارات تبقى أخف. المفتاح «الاهتزاز عند اللمس» في الإعدادات
/// محفوظ ومفعّل افتراضيًا، وكل المسارات تحترمه.
abstract final class AppHaptics {
  static const _prefsKey = 'haptics_enabled';

  static bool _enabled = true;

  /// هل الاهتزاز عند اللمس مفعّل في الإعدادات؟
  static bool get enabled => _enabled;

  /// تحميل اختيار المستخدم عند بدء التطبيق (الافتراضي: مفعّل).
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_prefsKey) ?? true;
  }

  /// حفظ الاختيار، مع اهتزاز تجريبي فوري قوي عند التفعيل حتى يحس
  /// المستخدم فورًا هل الاهتزاز يعمل على هاتفه.
  static Future<void> setEnabled(bool value) async {
    _enabled = value;
    if (value) HapticFeedback.vibrate();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
  }

  /// ضغطة زر/إجراء/تنقل — أقوى نبضة قياسية.
  static void tap() {
    if (_enabled) HapticFeedback.vibrate();
  }

  /// تبديل أو اختيار قيمة — أخف من الضغطة الأساسية.
  static void selection() {
    if (_enabled) HapticFeedback.mediumImpact();
  }
}
