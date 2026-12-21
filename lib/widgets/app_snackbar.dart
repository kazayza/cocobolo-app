import 'package:flutter/material.dart';

import '../services/app_colors.dart';
import '../services/design_tokens.dart';

/// نوع الرسالة — يحدد الأيقونة ولون الخلفية.
enum AppSnackType { success, error, warning, info }

/// الرسائل العائمة الموحدة لكل التطبيق — بديل نمط واحد عن
/// `ScaffoldMessenger.of(context).showSnackBar(SnackBar(...))` المتناثر.
///
/// الاستخدام:
/// ```dart
/// AppSnackbar.show(context, 'تم الحفظ بنجاح', type: AppSnackType.success);
/// ```
class AppSnackbar {
  AppSnackbar._();

  /// يعرض رسالة موحّدة (تعمل مع أي BuildContext صالح).
  static void show(
    BuildContext context,
    String message, {
    AppSnackType type = AppSnackType.info,
    Duration duration = const Duration(seconds: 3),
    String? actionLabel,
    VoidCallback? onAction,
    Color? backgroundColor,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    final bg = backgroundColor ?? _bg(type);
    // النص كحلي فوق الخلفيات الفاتحة (تحذير) وأبيض فوق الغامقة،
    // والخط من ثيم الإعدادات لا مفروضًا.
    final fg = bg.computeLuminance() > 0.30 ? AppColors.navy : Colors.white;
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(_icon(type), color: fg, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: base.copyWith(
                  color: fg,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.md),
        ),
        duration: duration,
        action: actionLabel == null
            ? null
            : SnackBarAction(
                label: actionLabel,
                textColor: fg,
                onPressed: onAction ?? () {},
              ),
      ),
    );
  }

  /// يحول لون خلفية قديم إلى النوع الموحّد — لترقية الاستدعاءات القديمة.
  /// اللون غير المعروف أو null يُعامل كرسالة معلوماتية.
  static AppSnackType typeFor(Color? color) {
    if (color == null) return AppSnackType.info;
    final v = color.toARGB32();
    const errors = {
      0xFFB3402A, 0xFFD96A52, 0xFFF44336, 0xFFE53935, 0xFFDC2626,
      0xFFEF5350, 0xFFE74C3C, 0xFFD32F2F, 0xFFF4511E, 0xFFFF5722,
      0xFFC62828, 0xFFB71C1C,
    };
    const successes = {
      0xFF2E7D5B, 0xFF4E9B77, 0xFF4CAF50, 0xFF43A047, 0xFF16A34A,
      0xFF2ECC71, 0xFF10B981, 0xFF059669, 0xFF66BB6A, 0xFF8BC34A,
      0xFF27AE60, 0xFF00C853,
    };
    const warnings = {
      0xFFC77F1A, 0xFFE09E3A, 0xFFFF9800, 0xFFFFA000, 0xFFFFA726,
      0xFFFF7043, 0xFFE67E22, 0xFFF1C40F, 0xFFFFCA28, 0xFFB45309,
      0xFFF57C00, 0xFFFF8F00, 0xFFEF6C00,
    };
    if (errors.contains(v)) return AppSnackType.error;
    if (successes.contains(v)) return AppSnackType.success;
    if (warnings.contains(v)) return AppSnackType.warning;
    return AppSnackType.info;
  }

  static IconData _icon(AppSnackType type) {
    switch (type) {
      case AppSnackType.success:
        return Icons.check_circle_rounded;
      case AppSnackType.error:
        return Icons.error_rounded;
      case AppSnackType.warning:
        return Icons.warning_amber_rounded;
      case AppSnackType.info:
        return Icons.info_rounded;
    }
  }

  static Color _bg(AppSnackType type) {
    switch (type) {
      case AppSnackType.success:
        return AppColors.success;
      case AppSnackType.error:
        return AppColors.error;
      case AppSnackType.warning:
        return AppColors.warning;
      case AppSnackType.info:
        return AppColors.info;
    }
  }
}
