import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/app_text_styles.dart';
import '../services/design_tokens.dart';
import '../services/icon_utils.dart';
import '../services/theme_service.dart';
import 'package:flutter/services.dart';

/// لفّة الاهتزاز الموحدة لأي إجراء (زر/لمسة) — تُمرَّر مكان callback
/// الأصلي دون تغيير السلوك (null يبقى null). موحّدة على [AppHaptics]
/// حتى تحترم مفتاح «الاهتزاز عند اللمس» في الإعدادات ونبضته المباشرة
/// المحسوسة على هاتف المالك، بدل نبضات HapticFeedback الخفيفة القديمة
/// التي كانت تتجاهل المفتاح.
VoidCallback? _hapticTap(VoidCallback? cb, {bool medium = false}) {
  if (cb == null) return null;
  return () {
    if (medium) {
      AppHaptics.selection();
    } else {
      AppHaptics.tap();
    }
    cb();
  };
}

/// حبر مكوّنات المجموعة: الألوان الدلالية/الهوية الممررة من الشاشات
/// (كحلي، ذهبي غامق، أحمر/أخضر/كهرماني/أزرق ثابت) باهتة أو شبه
/// غير مرئية على الأسطح الداكنة، فتُرفع لدرجات الخطة الليلية؛
/// والذهبي الصريح يُعمَّق نهارًا حتى يُقرأ على العاجي. غير ذلك
/// (ألوان علامات تجارية كواتساب) يبقى كما هو.
Color _kitInk(Color color, bool isDark) {
  if (color == AppColors.gold) return AppColors.classicGold(isDark);
  if (!isDark) return color;
  if (color == AppColors.navy || color == AppColors.goldDark) {
    return AppColors.goldLight;
  }
  if (color == AppColors.error) return AppColors.classicError(true);
  if (color == AppColors.success) return AppColors.classicSuccess(true);
  if (color == AppColors.warning) return AppColors.classicWarning(true);
  if (color == AppColors.info) return AppColors.classicInfo(true);
  if (color == AppColors.neutral) return AppColors.classicText2(true);
  return color;
}

/// أسماء عامة للهيرو الموحّد (الاسم القديم InventoryHero ما زال متوافقًا).
typedef AppHero = InventoryHero;
typedef AppHeroStat = InventoryHeroStat;

/// أسماء النظام للحالات (مُعرّفة أسفل الملف — design_kit هو المصدر الوحيد)
typedef AppLoadingState = AppLoading;
typedef AppEmptyState = AppEmpty;

/// ═══════════════════════════════════════════════════════════
///  مكوّنات نظام التصميم — COCOBOLO Design Kit
///  بطاقات وترويسات وشارات وأزرار واحدة لكل التطبيق،
///  مبنية بالكامل على [AppColors] و [AppSpacing] و [AppRadius].
/// ═══════════════════════════════════════════════════════════

/// البطاقة الموحدة: سطح + إطار خفيف + ظل ناعم + نصف قطر XL
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final VoidCallback? onTap;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.radius = AppRadius.xl,
    this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // سطح البطاقة: في الوضع الليلي نأخذ لون البطاقة من الهوية مباشرة
    // (AppColors.card = كحلي فاتح) — لا من surfaceContainerLow، لأن
    // ثيم التطبيق مبني بـ ColorScheme.fromSeed بلون ذهبي، فتولّد
    // حاويات الأسطح الليليّة من لوحة الذهبي اللونية فتخرج بُنّية
    // (#201B13) مناقضة لبقية الأسطح الكحلية. النهاري يبقى كما هو.
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ??
            (isDark
                ? AppColors.card(true)
                : theme.colorScheme.surfaceContainerLow),
        borderRadius: AppRadius.all(radius),
        border: Border.all(
          // حدّ البطاقة من الهوية مباشرة بالوضعين: ذهبي شعري ليلًا
          // وبيج ذهبي نهارًا («الكلاسي الهادئ») — لا من حاويات الثيم
          // المولّدة من لون التمييز حتى لا يتغير بإعداد المستخدم.
          color: AppColors.cardBorder(isDark),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );

    if (onTap == null) return card;
    return InkWell(
      onTap: _hapticTap(onTap),
      borderRadius: AppRadius.all(radius),
      child: card,
    );
  }
}

/// ترويسة قسم موحدة: شريط ملوّن + أيقونة اختيارية + عنوان + وصف + طرف
/// (نفس لغة ترويسة الرئيسية وتفاصيل الفاتورة — بصمة العلامة)
class AppSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color accent;
  final Widget? trailing;

  const AppSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.accent = AppColors.gold,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = _kitInk(accent, theme.brightness == Brightness.dark);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: ink,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        if (icon != null) ...[
          Icon(icon, size: 18, color: ink),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// بطاقة إحصائية صغيرة موحدة (قيمة ملوّنة + تسمية) — نمط قوائم الفواتير
class AppStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final String? tooltip;
  final bool selected;
  final VoidCallback? onTap;

  const AppStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    this.tooltip,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = _kitInk(color, theme.brightness == Brightness.dark);

    final content = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: selected
            ? ink.withValues(alpha: 0.18)
            : (theme.brightness == Brightness.dark
                ? AppColors.card(true)
                : theme.colorScheme.surfaceContainerLow),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(
          color: selected
              ? ink
              : (theme.brightness == Brightness.dark
                  ? AppColors.premiumStroke(true)
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.4)),
          width: selected ? 2 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: ink, size: 16),
          const SizedBox(height: 3),
          // القيمة تُصغَّر عند ضيق البطاقة بدل أن تُقتطع بنقاط (…)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AmountText(value: value, color: ink, size: 14),
          ),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    final tappable = Semantics(
      button: onTap != null,
      label: '$label: $value',
      child: GestureDetector(onTap: _hapticTap(onTap), child: content),
    );
    if (tooltip == null) return tappable;
    return Tooltip(message: tooltip!, child: tappable);
  }
}

/// شارة حالة موحدة — نسخة ناعمة (خلفية ملوّنة خفيفة) أو ممتلئة (لون صلب)
class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool filled;
  final bool small;

  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.filled = false,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = _kitInk(color, isDark);
    // الممتلئة: النص كحلي فوق الألوان الفاتحة (ذهبي/كهرماني/واتساب)
    // وأبيض فوق الغامقة، بدل أبيض دائمًا منخفض التباين على الفاتح.
    final fg = filled
        ? (color.computeLuminance() > 0.30 ? AppColors.navy : Colors.white)
        : ink;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 8 : 10,
        vertical: small ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: filled ? color : ink.withValues(alpha: 0.12),
        borderRadius: AppRadius.all(AppRadius.pill),
        border:
            filled ? null : Border.all(color: ink.withValues(alpha: 0.25)),
        boxShadow: filled
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.4),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: small ? 11 : 13, color: fg),
            const SizedBox(width: 5),
          ],
          // مرونة ضد الفيضان في الخانات الضيقة (بطاقات الشبكة مثلًا):
          // النص يُقتطع بنقاط بدل كسر التخطيط.
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: small ? 10.5 : 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// شارة حالة فاتورة — التعريف واللون والنص من [AppStatus.invoiceInfo]
class InvoiceStatusBadge extends StatelessWidget {
  final String? status;
  final bool filled;
  final bool small;

  const InvoiceStatusBadge({
    super.key,
    required this.status,
    this.filled = false,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) {
    final (color, label, icon) = AppStatus.invoiceInfo(status);
    return StatusBadge(
      label: label,
      color: color,
      icon: icon,
      filled: filled,
      small: small,
    );
  }
}

/// نص مبلغ موحد — وزن عريض واحد لكل أرقام الفلوس في التطبيق
class AmountText extends StatelessWidget {
  final String value;
  final double size;
  final Color? color;
  final FontWeight weight;

  const AmountText({
    super.key,
    required this.value,
    this.size = 14,
    this.color,
    this.weight = FontWeight.w900,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color ?? Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}

/// زر أساسي — كحلي ممتلئ
class PrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  const PrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final style = FilledButton.styleFrom(
      // داكنًا سطح كحلي أفتح بحد ذهبي حتى ينفصل الزر عن الخلفية
      backgroundColor: isDark ? AppColors.darkCard : AppColors.navy,
      foregroundColor: Colors.white,
      side: isDark
          ? BorderSide(color: AppColors.gold.withValues(alpha: 0.45))
          : null,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.all(AppRadius.md)),
    );
    // اسم الإجراء يُصغَّر عند الضيق/خط كبير ولا يُقصّ
    final labelWidget = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label, maxLines: 1),
    );

    if (icon == null) {
      return FilledButton(
        onPressed: _hapticTap(onPressed),
        style: style,
        child: labelWidget,
      );
    }
    return FilledButton.icon(
      onPressed: _hapticTap(onPressed),
      style: style,
      icon: Icon(icon, size: 18),
      label: Flexible(child: labelWidget),
    );
  }
}

/// زر ذهبي — للإجراء الأبرز في الشاشة (نص كحلي فوق ذهبي الهوية)
class GoldButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  const GoldButton({super.key, required this.label, this.icon, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      backgroundColor: AppColors.gold,
      foregroundColor: AppColors.navy,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.all(AppRadius.md)),
    );
    final labelWidget = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label, maxLines: 1),
    );

    if (icon == null) {
      return FilledButton(
        onPressed: _hapticTap(onPressed),
        style: style,
        child: labelWidget,
      );
    }
    return FilledButton.icon(
      onPressed: _hapticTap(onPressed),
      style: style,
      icon: Icon(icon, size: 18),
      label: Flexible(child: labelWidget),
    );
  }
}

/// رقاقة أيقونة إجراء موحدة — أيقونة بلون الإجراء فوق ظل ناعم من
/// اللون نفسه (المعالجة الوحيدة لأيقونات إجراءات التواصل في الكروت:
/// اتصال/واتساب/نسخ...). الحجم القياسي للشعار 16 والحشوة 6.
class AppIconChip extends StatelessWidget {
  final dynamic icon;
  final Color color;
  final VoidCallback onTap;
  final double size;
  final String? tooltip;

  const AppIconChip({
    super.key,
    required this.icon,
    required this.color,
    required this.onTap,
    this.size = 16,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = _kitInk(color, isDark);

    final chip = Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        onTap: _hapticTap(onTap),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: isDark ? 0.2 : 0.1),
            borderRadius: AppRadius.all(AppRadius.xs),
          ),
          child: compatIcon(icon, size: size, color: ink),
        ),
      ),
    );

    if (tooltip == null) return chip;
    return Tooltip(message: tooltip!, child: chip);
  }
}

/// رقاقة واتساب الرسمية — شعار واتساب (FontAwesome) بأخضر العلامة
/// [AppColors.whatsapp] فوق ظل ناعم منه. هذه هي المعالجة الوحيدة
/// المعتمدة لأي إجراء يفتح واتساب في كروت العملاء/الفرص/الليدز.
class WhatsAppChip extends StatelessWidget {
  final VoidCallback onTap;
  final double size;

  const WhatsAppChip({super.key, required this.onTap, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return AppIconChip(
      icon: FontAwesomeIcons.whatsapp,
      color: AppColors.whatsapp,
      size: size,
      tooltip: 'واتساب',
      onTap: onTap,
    );
  }
}

/// زر إجراء ناعم ملوّن بعرض كامل — نمط أزرار تفاصيل الفاتورة
/// (خلفية ملوّنة خفيفة + إطار + نص وأيقونة بلون الإجراء)
class AppButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const AppButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = _kitInk(
      color,
      Theme.of(context).brightness == Brightness.dark,
    );
    return Material(
      color: ink.withValues(alpha: 0.09),
      borderRadius: AppRadius.all(AppRadius.lg),
      child: InkWell(
        onTap: _hapticTap(onTap),
        borderRadius: AppRadius.all(AppRadius.lg),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: AppRadius.all(AppRadius.lg),
            border: Border.all(color: ink.withValues(alpha: 0.28)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: ink),
              const SizedBox(width: 10),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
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
}

/// ═══════════════════════════════════════════════════════════
///  حالات الشاشة الموحدة — (مُنقلة من app_states.dart)
///  design_kit هو المصدر الوحيد للحالات؛ app_states.dart صار
///  ملف تصدير للتوافق الخلفي مع الشاشات القديمة.
/// ═══════════════════════════════════════════════════════════

/// حالة تحميل موحدة مع سكلتون متلألئ.
class AppLoading extends StatelessWidget {
  final String? message;
  final bool showSkeleton;

  const AppLoading({super.key, this.message, this.showSkeleton = false});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: message ?? 'جارٍ التحميل',
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final isDark = ThemeService().isDarkMode;

    if (showSkeleton) {
      return ListView.builder(
        itemCount: 6,
        itemBuilder: (_, i) => Container(
          margin: const EdgeInsets.only(bottom: 16),
          height: 100,
          decoration: BoxDecoration(
            color: AppColors.card(isDark),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                margin: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.inputFill(isDark),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: double.infinity,
                      height: 12,
                      decoration: BoxDecoration(
                        color: AppColors.inputFill(isDark),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ).animate().shimmer(),
                    const SizedBox(height: 8),
                    Container(
                      width: 60,
                      height: 12,
                      decoration: BoxDecoration(
                        color: AppColors.inputFill(isDark),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ).animate().shimmer(delay: 200.ms),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const CircularProgressIndicator(
              color: AppColors.gold,
              strokeWidth: 3,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 16),
            Text(
              message!,
              style: AppTextStyles.bodyMedium(isDark),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// حالة خطأ موحدة مع زر إعادة المحاولة.
class AppError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final String? retryLabel;

  const AppError({
    super.key,
    required this.message,
    required this.onRetry,
    this.retryLabel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService().isDarkMode;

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
                color: AppColors.classicError(isDark).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 42,
                color: AppColors.classicError(isDark),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'حدث خطأ',
              style: AppTextStyles.headlineSmall(isDark),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: AppTextStyles.bodyMedium(isDark),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _hapticTap(onRetry),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(retryLabel ?? 'إعادة المحاولة', maxLines: 1),
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: isDark ? AppColors.darkCard : AppColors.navy,
                foregroundColor: Colors.white,
                side: isDark
                    ? BorderSide(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      )
                    : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// حالة فارغة موحدة مع زر تحديث اختياري.
class AppEmpty extends StatelessWidget {
  final String message;
  final String? hint;
  final IconData? icon;
  final VoidCallback? onRefresh;
  final String? refreshLabel;

  const AppEmpty({
    super.key,
    required this.message,
    this.hint,
    this.icon,
    this.onRefresh,
    this.refreshLabel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService().isDarkMode;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon ?? Icons.inbox_rounded,
                size: 40,
                color: AppColors.classicGold(isDark),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              style: AppTextStyles.headlineSmall(isDark),
              textAlign: TextAlign.center,
            ),
            if (hint != null) ...[
              const SizedBox(height: 6),
              Text(
                hint!,
                style: AppTextStyles.bodySmall(isDark),
                textAlign: TextAlign.center,
              ),
            ],
            if (onRefresh != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _hapticTap(onRefresh),
                icon: Icon(
                  Icons.refresh_rounded,
                  color: AppColors.classicGold(isDark),
                ),
                label: Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(refreshLabel ?? 'تحديث', maxLines: 1),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.classicGold(isDark),
                  side: BorderSide(color: AppColors.classicGold(isDark)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════
///  طبقات مدمجة من crm_design_system.dart (حُذف — الكود المستخدم
///  فقط نُقل هنا بنفس السلوك البصري)
/// ═══════════════════════════════════════════════════════════

/// طبقة تغطية \"جارٍ التنفيذ\" — تُستخدم فوق Stack أثناء الحفظ/الاعتماد
/// (شاشات الجرد واعتماد الفاتورة).
class AppBusyOverlay extends StatelessWidget {
  final String text;

  const AppBusyOverlay({super.key, this.text = 'جاري التنفيذ...'});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: text,
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final dark = ThemeService().isDarkMode;
    return Container(
      color: Colors.black.withValues(alpha: 0.55),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.card(dark),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 20,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: AppColors.gold),
              const SizedBox(height: 12),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.text(dark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// بطاقة قسم بأيقونة ملوّنة + فاصل + عمود محتوى
/// (بنفس توقيع CrmDesignSystem.sectionCard القديم).
class AppSectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final Widget child;
  final Widget? trailing;

  const AppSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final dark = ThemeService().isDarkMode;
    final ink = _kitInk(color, dark);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card(dark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.divider(dark).withValues(alpha: 0.4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.20 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: ink),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppColors.text(dark),
                  ),
                ),
              ),
              if (trailing != null) trailing!,
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: AppColors.divider(dark)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════
///  Hero الترويسة المموّجة — (مُنقل من premium_ui.dart المحذوف)
///  خلفية تدرّج كحلي + أيقونة ذهبية — لشريط SliverAppBar المطوي.
/// ═══════════════════════════════════════════════════════════
class PremiumHero extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final double expandedHeight;

  const PremiumHero({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.expandedHeight = 132,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.navyDark,
            AppColors.navy,
            AppColors.navyLight,
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -50,
            left: -30,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            top: 20,
            right: 20,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.06),
                shape: BoxShape.circle,
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 44, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.gold.withValues(alpha: 0.32),
                          ),
                        ),
                        child: Icon(
                          icon,
                          color: AppColors.gold,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.goldLight,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}


// ==========================================================================
// طبقة مكوّنات المخزون (مدمجة من inventory_design.dart — ملف التوافق يعيد التصدير)
// ==========================================================================

class InventoryHeroStat {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const InventoryHeroStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });
}

class InventoryHero extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<InventoryHeroStat> stats;
  final Widget? action;

  const InventoryHero({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.stats = const [],
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navy, AppPalette.navyMid, AppPalette.navyMid2],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -50,
            left: -35,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(icon, color: AppColors.gold, size: 28),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (action != null) ...[
                    const SizedBox(width: 8),
                    action!,
                  ],
                ],
              ),
              if (stats.isNotEmpty) ...[
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: stats
                        .map(
                          (stat) => Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: _HeroStatCard(stat: stat),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStatCard extends StatelessWidget {
  final InventoryHeroStat stat;

  const _HeroStatCard({required this.stat});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 116),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              // السطح كحلي دائمًا: الحبر بدرجة ليلية حتى لو الوضع فاتح
              color: _kitInk(stat.color, true).withValues(alpha: 0.17),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              stat.icon,
              color: _kitInk(stat.color, true),
              size: 16,
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stat.value,
                maxLines: 1,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                stat.label,
                maxLines: 1,
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class InventorySection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final Widget child;
  final Widget? trailing;

  const InventorySection({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final dark = ThemeService().isDarkMode;
    final ink = _kitInk(color, dark);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card(dark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: dark ? Colors.white10 : AppPalette.slate200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.18 : 0.045),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: ink, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text(dark),
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textSecondary(dark),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class InventoryMetricCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const InventoryMetricCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final dark = ThemeService().isDarkMode;
    final ink = _kitInk(color, dark);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: dark ? 0.15 : 0.075),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: ink.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: ink.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: ink, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: ink,
                    ),
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textSecondary(dark),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

InputDecoration inventoryInputDecoration(
  BuildContext context, {
  required String label,
  required IconData icon,
  String? hint,
}) {
  final dark = ThemeService().isDarkMode;
  return InputDecoration(
    labelText: label,
    hintText: hint,
    labelStyle: TextStyle(
      fontSize: 11.5,
      color: AppColors.textSecondary(dark),
    ),
    floatingLabelStyle: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: AppColors.classicGold(dark),
    ),
    hintStyle: TextStyle(
      fontSize: 11,
      color: AppColors.textSecondary(dark),
    ),
    prefixIcon: Icon(icon, color: AppColors.classicGold(dark), size: 19),
    filled: true,
    fillColor: AppColors.classicInner(dark),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: AppColors.classicBorder(dark)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
  );
}

/// ═══════════════════════════════════════════════════════════
///  حقول الإدخال والبحث وصفوف القوائم الموحدة — بند مكتبة
///  المكونات: جاهزة للتبني التدريجي في الشاشات، ولا تُفرض على
///  أي شاشة قائمة. الهوية: كحلي #102139 وذهبي محدود #C8A95E
///  على عاجي #F7F1E5 نهارًا، وكحلي #0B192B/#172B49 وذهبي
///  فاتح #E1C477 ليلًا — كل الألوان من عائلة classic في
///  [AppColors] بتباين صريح للوضعين. لا عائلة خط مفروضة في
///  أي مكوّن هنا: الأنماط تُبنى على textTheme الثيم بـ copyWith
///  فيرث كل مكوّن خط إعدادات المستخدم وحجمه كما هو.
/// ═══════════════════════════════════════════════════════════

/// زخرفة الحقول الموحدة — مصدر واحد لشكل [AppTextField]
/// و[AppSearchField]: تعبئة داخلية هادئة، حدّ بيج نهارًا وذهبي
/// شعري ليلًا، وتركيز ذهبي واضح، وخطأ بلون الحالة الليلي/النهاري.
InputDecoration _appFieldDecoration(
  BuildContext context, {
  String? label,
  String? hint,
  String? helperText,
  String? errorText,
  IconData? prefixIcon,
  Widget? suffixIcon,
  bool enabled = true,
  double radius = AppRadius.md,
  Color? fillColor,
  EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
    horizontal: AppSpacing.md,
    vertical: 14,
  ),
}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final base = theme.textTheme.bodyMedium ?? const TextStyle();

  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: AppRadius.all(radius),
        borderSide: BorderSide(color: color, width: width),
      );

  final error = AppColors.classicError(isDark);
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helperText,
    errorText: errorText,
    // التسمية العائمة ذهبية عميقة نهارًا وشامبين ليلًا حتى تُقرأ
    // فوق التعبئة في الوضعين، والتلميح بلون التلميح المعتمد.
    labelStyle: base.copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      color: AppColors.classicText2(isDark),
    ),
    floatingLabelStyle: base.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: AppColors.classicGold(isDark),
    ),
    hintStyle: base.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: AppColors.classicHint(isDark),
    ),
    helperStyle: base.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w500,
      color: AppColors.classicText2(isDark),
    ),
    errorStyle: base.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      color: error,
    ),
    counterStyle: base.copyWith(
      fontSize: 11,
      color: AppColors.classicHint(isDark),
    ),
    prefixIcon: prefixIcon == null
        ? null
        : Icon(
            prefixIcon,
            size: 20,
            color: enabled
                ? AppColors.classicGold(isDark)
                : AppColors.classicHint(isDark),
          ),
    prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    suffixIcon: suffixIcon,
    suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
    filled: true,
    fillColor: (fillColor ?? AppColors.classicInner(isDark)).withValues(
      alpha: enabled ? 1 : 0.55,
    ),
    border: border(AppColors.classicBorder(isDark)),
    enabledBorder: border(AppColors.classicBorder(isDark)),
    disabledBorder: border(
      AppColors.classicBorder(isDark).withValues(alpha: 0.6),
    ),
    focusedBorder: border(isDark ? AppColors.goldLight : AppColors.gold, 1.4),
    errorBorder: border(error.withValues(alpha: 0.7)),
    focusedErrorBorder: border(error, 1.4),
    contentPadding: contentPadding,
  );
}

/// حقل نص موحد لكل نماذج التطبيق — بديل جاهز عن أي TextField
/// مزيّن يدويًا في الشاشات، بنفس الهوية وخط الإعدادات.
///
/// يدعم التحقق ([validator]) داخل Form، وزر إظهار/إخفاء تلقائي
/// عند [obscureText] (يُلغى بـ [showVisibilityToggle] = false،
/// وإذا مُرّر [suffixIcon] ظهر بجانبه)، ونجمة الحقل المطلوب
/// بـ [required]. مرن عند خط كبير: الارتفاع ينمو مع قياس النص
/// ولا يوجد ارتفاع ثابت يقتطع التسمية أو النص.
///
/// ```dart
/// AppTextField(
///   controller: nameController,
///   label: 'اسم العميل',
///   hint: 'اكتب الاسم بالكامل',
///   prefixIcon: Icons.person_rounded,
///   required: true,
///   validator: (v) => (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
/// )
/// ```
class AppTextField extends StatefulWidget {
  final TextEditingController? controller;
  final String? initialValue;
  final FocusNode? focusNode;
  final String? label;
  final String? hint;
  final String? helperText;
  final String? errorText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextDirection? textDirection;
  final bool obscureText;
  final bool showVisibilityToggle;
  final bool enabled;
  final bool readOnly;
  final bool required;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final VoidCallback? onTap;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final bool autocorrect;
  final bool enableSuggestions;

  const AppTextField({
    super.key,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.label,
    this.hint,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffixIcon,
    this.keyboardType,
    this.textInputAction,
    this.textDirection,
    this.obscureText = false,
    this.showVisibilityToggle = true,
    this.enabled = true,
    this.readOnly = false,
    this.required = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
    this.onTap,
    this.inputFormatters,
    this.autofillHints,
    this.autocorrect = true,
    this.enableSuggestions = true,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _obscured = widget.obscureText;

  @override
  void didUpdateWidget(AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.obscureText != oldWidget.obscureText) {
      _obscured = widget.obscureText;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final base = theme.textTheme.bodyMedium ?? const TextStyle();

    Widget? suffix = widget.suffixIcon;
    if (widget.obscureText && widget.showVisibilityToggle) {
      final toggle = IconButton(
        tooltip: _obscured ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
        icon: Icon(
          _obscured ? Icons.visibility_rounded : Icons.visibility_off_rounded,
          size: 20,
          color: AppColors.classicText2(isDark),
        ),
        onPressed: widget.enabled
            ? () {
                AppHaptics.selection();
                setState(() => _obscured = !_obscured);
              }
            : null,
      );
      suffix = suffix == null
          ? toggle
          : Row(mainAxisSize: MainAxisSize.min, children: [suffix, toggle]);
    }

    return TextFormField(
      controller: widget.controller,
      initialValue: widget.initialValue,
      focusNode: widget.focusNode,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      obscureText: _obscured,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      textDirection: widget.textDirection,
      maxLines: widget.obscureText ? 1 : widget.maxLines,
      minLines: widget.minLines,
      maxLength: widget.maxLength,
      validator: widget.validator,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onFieldSubmitted,
      onTap: widget.onTap,
      inputFormatters: widget.inputFormatters,
      autofillHints: widget.autofillHints,
      autocorrect: widget.autocorrect,
      enableSuggestions: widget.enableSuggestions,
      textAlignVertical: (widget.maxLines ?? 1) > 1
          ? TextAlignVertical.top
          : TextAlignVertical.center,
      cursorColor: AppColors.classicGold(isDark),
      style: base.copyWith(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        color: widget.enabled
            ? AppColors.classicText(isDark)
            : AppColors.classicText2(isDark),
      ),
      decoration: _appFieldDecoration(
        context,
        label: widget.label == null
            ? null
            : (widget.required ? '${widget.label} *' : widget.label),
        hint: widget.hint,
        helperText: widget.helperText,
        errorText: widget.errorText,
        prefixIcon: widget.prefixIcon,
        suffixIcon: suffix,
        enabled: widget.enabled,
      ),
    );
  }
}

/// حقل بحث موحد — نفس لغة بحث الرئيسية والليدز والفرص: سطح
/// أبيض نهارًا وكحلي بطاقة ليلًا فوق خلفية الشاشة، أيقونة بحث
/// ذهبية، وزر مسح يظهر فقط عند وجود نص ويمسح دون إغلاق لوحة
/// المفاتيح. الاهتزاز عند المسح يحترم مفتاح «الاهتزاز عند
/// اللمس» في الإعدادات عبر [AppHaptics].
///
/// بدون [controller] يدير الحقل نصّه داخليًا ويُبلّغ بـ
/// [onChanged] فقط. [trailing] عنصر اختياري داخل الحقل بعد زر
/// المسح (زر فلترة مثلًا) — الشاشة تبقى مالكة لمنطقه.
///
/// ```dart
/// AppSearchField(
///   controller: searchController,
///   hint: 'ابحث بالاسم أو رقم الهاتف...',
///   onChanged: (q) => setState(() => _query = q),
/// )
/// ```
class AppSearchField extends StatefulWidget {
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final Widget? trailing;
  final bool autofocus;
  final bool enabled;
  final double radius;

  const AppSearchField({
    super.key,
    this.controller,
    this.hint = 'ابحث...',
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.trailing,
    this.autofocus = false,
    this.enabled = true,
    this.radius = AppRadius.pill,
  });

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  TextEditingController? _ownController;
  bool _hasText = false;

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());

  @override
  void initState() {
    super.initState();
    _hasText = _controller.text.isNotEmpty;
    _controller.addListener(_syncHasText);
  }

  @override
  void didUpdateWidget(AppSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      (oldWidget.controller ?? _ownController)?.removeListener(_syncHasText);
      _hasText = _controller.text.isNotEmpty;
      _controller.addListener(_syncHasText);
    }
  }

  @override
  void dispose() {
    (widget.controller ?? _ownController)?.removeListener(_syncHasText);
    _ownController?.dispose();
    super.dispose();
  }

  void _syncHasText() {
    final has = _controller.text.isNotEmpty;
    if (has != _hasText && mounted) setState(() => _hasText = has);
  }

  void _clear() {
    AppHaptics.selection();
    _controller.clear();
    widget.onChanged?.call('');
    widget.onClear?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final base = theme.textTheme.bodyMedium ?? const TextStyle();

    final suffixChildren = <Widget>[
      if (_hasText && widget.enabled)
        IconButton(
          tooltip: 'مسح البحث',
          icon: Icon(
            Icons.close_rounded,
            size: 18,
            color: AppColors.classicText2(isDark),
          ),
          onPressed: _clear,
        ),
      if (widget.trailing != null) widget.trailing!,
    ];

    return TextField(
      controller: _controller,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      textInputAction: TextInputAction.search,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      cursorColor: AppColors.classicGold(isDark),
      style: base.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: widget.enabled
            ? AppColors.classicText(isDark)
            : AppColors.classicText2(isDark),
      ),
      decoration: _appFieldDecoration(
        context,
        hint: widget.hint,
        prefixIcon: Icons.search_rounded,
        suffixIcon: suffixChildren.isEmpty
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: suffixChildren),
        enabled: widget.enabled,
        radius: widget.radius,
        // البحث يجلس فوق خلفية الشاشة لا داخل بطاقة: سطح البطاقة
        // الأبيض/الكحلي يفصله عن العاجي/الخلفية الداكنة.
        fillColor: AppColors.classicCard(isDark),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 13,
        ),
      ),
    );
  }
}

/// صف قائمة موحد — بطاقة بيضاء/كحلية بحدّ الهوية، أيقونة في
/// بلاطة هادئة، عنوان ووصف، وطرف اختياري. بديل جاهز عن صفوف
/// القوائم المزيّنة يدويًا (إعدادات، قوائم اختيار، نتائج بحث).
///
/// [leading] يلغي بلاطة [leadingIcon] إن مُرّر (صورة عضو مثلًا).
/// [trailing] لأي عنصر طرفي ([StatusBadge] أو مفتاح تبديل)،
/// و[trailingText] لقيمة نصية قصيرة تُقتطع بنقاط عند الضيق،
/// و[showChevron] لسهم الانتقال. [selected] يبرز الصف بحدّ
/// ذهبي وتعبئة ذهبية خفيفة. اللمس يهتز عبر [AppHaptics] فيحترم
/// مفتاح الإعدادات، و[enabled] = false يعطّل اللمس ويخفت الصف.
///
/// مرن عند خط كبير/عرض ضيق: العنوان والوصف مرنان ويُقتطعان
/// بنقاط بدل كسر التخطيط، وارتفاع الصف ينمو مع قياس النص.
///
/// ```dart
/// AppListTile(
///   leadingIcon: Icons.person_rounded,
///   title: 'العملاء',
///   subtitle: 'كل العملاء المسجلين',
///   showChevron: true,
///   onTap: () {},
/// )
/// ```
class AppListTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? leadingIcon;
  final Widget? leading;
  final Color? accentColor;
  final Widget? trailing;
  final String? trailingText;
  final bool showChevron;
  final bool selected;
  final bool enabled;
  final bool dense;
  final int titleMaxLines;
  final int subtitleMaxLines;
  final VoidCallback? onTap;

  const AppListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon,
    this.leading,
    this.accentColor,
    this.trailing,
    this.trailingText,
    this.showChevron = false,
    this.selected = false,
    this.enabled = true,
    this.dense = false,
    this.titleMaxLines = 1,
    this.subtitleMaxLines = 2,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final base = theme.textTheme.bodyMedium ?? const TextStyle();
    final accent =
        accentColor == null ? null : _kitInk(accentColor!, isDark);

    final fill = selected
        ? Color.alphaBlend(
            AppColors.gold.withValues(alpha: isDark ? 0.16 : 0.10),
            AppColors.classicCard(isDark),
          )
        : AppColors.classicCard(isDark);

    Widget? leadingWidget = leading;
    if (leadingWidget == null && leadingIcon != null) {
      leadingWidget = Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: accent != null
              ? accent.withValues(alpha: isDark ? 0.20 : 0.10)
              : (isDark
                    ? AppColors.gold.withValues(alpha: 0.14)
                    : AppColors.navy.withValues(alpha: 0.07)),
          borderRadius: AppRadius.all(AppRadius.sm),
        ),
        child: Icon(
          leadingIcon,
          size: 21,
          color: accent ?? (isDark ? AppColors.goldLight : AppColors.navy),
        ),
      );
    }

    final row = Row(
      children: [
        if (leadingWidget != null) ...[
          leadingWidget,
          const SizedBox(width: AppSpacing.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: titleMaxLines,
                overflow: TextOverflow.ellipsis,
                style: base.copyWith(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.classicText(isDark),
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: subtitleMaxLines,
                  overflow: TextOverflow.ellipsis,
                  style: base.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.classicText2(isDark),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailingText != null) ...[
          const SizedBox(width: AppSpacing.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Text(
              trailingText!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: base.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.classicText2(isDark),
              ),
            ),
          ),
        ],
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
        if (showChevron) ...[
          const SizedBox(width: AppSpacing.xs),
          Icon(
            // التطبيق عربي RTL: الانتقال للأمام نحو اليسار.
            Icons.chevron_left_rounded,
            size: 20,
            color: AppColors.classicHint(isDark),
          ),
        ],
      ],
    );

    final tile = Container(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: dense ? 10 : 14,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: AppRadius.all(AppRadius.lg),
        border: Border.all(
          color: selected
              ? (isDark ? AppColors.goldLight : AppColors.gold)
              : AppColors.classicBorder(isDark),
          width: selected ? 1.4 : 1,
        ),
      ),
      child: row,
    );

    final tappable = onTap != null && enabled;
    Widget result = tile;
    if (tappable) {
      result = Material(
        color: Colors.transparent,
        borderRadius: AppRadius.all(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: AppRadius.all(AppRadius.lg),
          onTap: () {
            AppHaptics.tap();
            onTap!();
          },
          child: tile,
        ),
      );
    }
    if (!enabled) result = Opacity(opacity: 0.55, child: result);
    return Semantics(
      button: tappable,
      selected: selected,
      enabled: enabled,
      label: subtitle == null ? title : '$title، $subtitle',
      child: result,
    );
  }
}
