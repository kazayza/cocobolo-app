import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/app_colors.dart';
import '../services/app_text_styles.dart';
import '../services/design_tokens.dart';
import '../services/icon_utils.dart';
import '../services/theme_service.dart';
import 'package:flutter/services.dart';

/// لفّة الاهتزاز الموحدة لأي إجراء (زر/لمسة) — تُمرَّر مكان callback
/// الأصلي دون تغيير السلوك (null يبقى null).
VoidCallback? _hapticTap(VoidCallback? cb, {bool medium = false}) {
  if (cb == null) return null;
  return () {
    if (medium) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
    cb();
  };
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

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        if (icon != null) ...[
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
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

    final content = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: selected
            ? color.withValues(alpha: 0.18)
            : (theme.brightness == Brightness.dark
                ? AppColors.card(true)
                : theme.colorScheme.surfaceContainerLow),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(
          color: selected
              ? color
              : (theme.brightness == Brightness.dark
                  ? AppColors.premiumStroke(true)
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.4)),
          width: selected ? 2 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(height: 3),
          // القيمة تُصغَّر عند ضيق البطاقة بدل أن تُقتطع بنقاط (…)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AmountText(value: value, color: color, size: 14),
          ),
          Text(
            label,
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
    final fg = filled ? Colors.white : color;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 8 : 10,
        vertical: small ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.12),
        borderRadius: AppRadius.all(AppRadius.pill),
        border:
            filled ? null : Border.all(color: color.withValues(alpha: 0.25)),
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
    final style = FilledButton.styleFrom(
      backgroundColor: AppColors.navy,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.all(AppRadius.md)),
    );

    if (icon == null) {
      return FilledButton(
        onPressed: _hapticTap(onPressed),
        style: style,
        child: Text(label),
      );
    }
    return FilledButton.icon(
      onPressed: _hapticTap(onPressed),
      style: style,
      icon: Icon(icon, size: 18),
      label: Text(label),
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
      padding: const EdgeInsets.symmetric(vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.all(AppRadius.md)),
    );

    if (icon == null) {
      return FilledButton(
        onPressed: _hapticTap(onPressed),
        style: style,
        child: Text(label),
      );
    }
    return FilledButton.icon(
      onPressed: _hapticTap(onPressed),
      style: style,
      icon: Icon(icon, size: 18),
      label: Text(label),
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

    final chip = Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        onTap: _hapticTap(onTap),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: isDark ? 0.2 : 0.1),
            borderRadius: AppRadius.all(AppRadius.xs),
          ),
          child: compatIcon(icon, size: size, color: color),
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
    return Material(
      color: color.withValues(alpha: 0.09),
      borderRadius: AppRadius.all(AppRadius.lg),
      child: InkWell(
        onTap: _hapticTap(onTap),
        borderRadius: AppRadius.all(AppRadius.lg),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: AppRadius.all(AppRadius.lg),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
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
                color: AppColors.error.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 42,
                color: AppColors.error,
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
              label: Text(retryLabel ?? 'إعادة المحاولة'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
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
                color: AppColors.gold,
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
                icon: const Icon(Icons.refresh_rounded, color: AppColors.gold),
                label: Text(refreshLabel ?? 'تحديث'),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppColors.gold),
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
                style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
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
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.cairo(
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
                  color: color,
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
                              style: GoogleFonts.cairo(
                                color: AppColors.goldLight,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                            Text(
                              title,
                              style: GoogleFonts.cairo(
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
                          style: GoogleFonts.cairo(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: GoogleFonts.cairo(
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
              color: stat.color.withValues(alpha: 0.17),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(stat.icon, color: stat.color, size: 16),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stat.value,
                style: GoogleFonts.cairo(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                stat.label,
                style: GoogleFonts.cairo(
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
                  color: color.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.cairo(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text(dark),
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: GoogleFonts.cairo(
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
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.15 : 0.075),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 20),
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
                    style: GoogleFonts.cairo(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: color,
                    ),
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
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
    labelStyle: GoogleFonts.cairo(fontSize: 11.5),
    hintStyle: GoogleFonts.cairo(
      fontSize: 11,
      color: AppColors.textSecondary(dark),
    ),
    prefixIcon: Icon(icon, color: AppColors.gold, size: 19),
    filled: true,
    fillColor: dark ? AppPalette.navyCard : AppPalette.slate50,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(
        color: dark ? Colors.white12 : AppPalette.slate200,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
  );
}
