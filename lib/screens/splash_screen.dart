import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/app_colors.dart';

/// ─────────────────────────────────────────────────────────────
///  Splash COCOBOLO — النسخة المعتمدة من المالك (معاينة الفيديو)
///  خلفية كحلية عميقة بمركز مضيء خفيف، ثم:
///  1. مونوجرام اللوجو الذهبي يظهر ويرتفع بلطف
///  2. COCOBOLO تترسم حرفًا حرفًا من اليسار لليمين بخط ذهبي
///     شعري (آرت ديكو) بتدرّج شمبين→ذهبي وتوهّج دافئ خفيف
///  3. خط شعري يتمدد من المنتصف وتحته معيّن في الوسط
///  4. لمعة تعدي على الكلمة مرة واحدة
///  5. تلاشي ناعم ثم الانتقال — بلا تكرار، ~2.9 ثانية
/// ─────────────────────────────────────────────────────────────
class SplashScreen extends StatefulWidget {
  final VoidCallback? onFinished;

  /// تقصير الانتظار: يُستخدم فقط عند وجود حمول إشعار معلّق من بدء بارد،
  /// حتى يفتح هدف الإشعار بسرعة. البدء العادي لا يتغيّر إطلاقًا.
  final bool fastFinish;

  const SplashScreen({super.key, this.onFinished, this.fastFinish = false});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const String _word = 'COCOBOLO';
  static const Duration _duration = Duration(milliseconds: 2900);

  late final AnimationController _controller;

  Timer? _timer;
  bool _finished = false;

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    widget.onFinished?.call();
  }

  @override
  void didUpdateWidget(covariant SplashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // اكتُشف الحمول المعلّق بعد بدء الشاشة أصلًا: لا ننتظر المؤقّت الطويل.
    if (widget.fastFinish && !oldWidget.fastFinish && !_finished) {
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 300), _finish);
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration)
      ..forward();

    // بعد التلاشي الكامل → نستدعي onFinished.
    _timer = Timer(
      Duration(milliseconds: widget.fastFinish ? 700 : 2950),
      _finish,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// نافذة ظهور كل حرف: تبدأ بعد المونوجرام وتتتابع من اليسار
  Interval _letterWindow(int i) {
    final start = 0.24 + i * 0.055;
    return Interval(start, start + 0.20, curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.classicDarkBg,
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;

          // المونوجرام: ظهور + ارتفاع خفيف
          final monogram = CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.0, 0.30, curve: Curves.easeOutCubic),
          );

          // الخط الشعري + المعيّن: يتمدد من المنتصف
          final hairline = CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.70, 0.86, curve: Curves.easeOutCubic),
          );

          // اللمعة: تمر مرة واحدة بعد اكتمال الكلمة
          final shimmerT = CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.78, 0.97, curve: Curves.easeInOut),
          ).value;

          // التلاشي الختامي
          final outro = CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.93, 1.0, curve: Curves.easeIn),
          ).value;

          return Opacity(
            opacity: 1 - outro,
            child: Stack(
              children: [
                // ── الخلفية: كحلي عميق بمركز مضيء دافئ خفيف ──
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      radius: 1.15,
                      colors: [AppColors.darkSurface, AppColors.classicDarkBg],
                    ),
                  ),
                  child: SizedBox.expand(),
                ),

                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // ── المونوجرام ─────────────────────────
                    Opacity(
                      opacity: monogram.value,
                      child: Transform.translate(
                        offset: Offset(0, 14 * (1 - monogram.value)),
                        child: ShaderMask(
                          blendMode: BlendMode.srcATop,
                          shaderCallback: (rect) => const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [AppColors.goldLight, AppPalette.goldMetal],
                          ).createShader(rect),
                          child: ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(
                              sigmaX: 0.4,
                              sigmaY: 0.4,
                            ),
                            child: Image.asset(
                              'assets/images/logo.png',
                              width: 108,
                              height: 108,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.diamond_outlined,
                                size: 96,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                      const SizedBox(height: 34),

                      // ── الكلمة: حرف حرف بخط شعري متدرج ────
                      _Wordmark(
                        word: _word,
                        letterOpacity: [
                          for (var i = 0; i < _word.length; i++)
                            CurvedAnimation(
                              parent: _controller,
                              curve: _letterWindow(i),
                            ).value,
                        ],
                        shimmerT: t < 0.78 ? 0 : shimmerT,
                      ),

                      const SizedBox(height: 18),

                      // ── الخط الشعري + المعيّن ──────────────
                      Opacity(
                        opacity: hairline.value,
                        child: SizedBox(
                          width: 190,
                          height: 14,
                          child: CustomPaint(
                            painter: _DecoLinePainter(
                              progress: hairline.value,
                              color: AppColors.classicGoldChampagne,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── توقيع المالك — ثابت مكانه كما كان ───────
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 26,
                  child: Opacity(
                    opacity: monogram.value,
                    child: const Column(
                      children: [
                        Text(
                          '© 2026 COCOBOLO — جميع الحقوق محفوظة',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.darkTextHint,
                            fontSize: 10,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'تصميم وتطوير: أحمد الرفاعى',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.darkTextHint,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// كلمة COCOBOLO مرسومة بحدود ذهبية شعرية (آرت ديكو) مع توهّج
/// دافئ خفيف ولمعة تعرض مرة واحدة.
class _Wordmark extends StatelessWidget {
  final String word;
  final List<double> letterOpacity;
  final double shimmerT;

  const _Wordmark({
    required this.word,
    required this.letterOpacity,
    required this.shimmerT,
  });

  @override
  Widget build(BuildContext context) {
    Widget letters = Directionality(
      textDirection: ui.TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < word.length; i++)
            Opacity(
              opacity: letterOpacity[i],
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - letterOpacity[i])),
                child: Text(
                  word[i],
                  style: TextStyle(
                    fontFamily: 'Alexandria',
                    fontSize: 34,
                    letterSpacing: 2,
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = 1.1
                      ..color = Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    // التدرج الذهبي على الحدود
    letters = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [AppColors.goldLight, AppPalette.goldMetal],
      ).createShader(rect),
      child: letters,
    );

    // اللمعة: تدرج أبيض ضيق يمشي عبر الكلمة مرة واحدة
    if (shimmerT > 0 && shimmerT < 1) {
      final center = -0.3 + shimmerT * 1.6;
      letters = ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment(center - 0.35, 0),
          end: Alignment(center + 0.35, 0),
          colors: const [
            Colors.transparent,
            AppPalette.white40,
            Colors.transparent,
          ],
        ).createShader(rect),
        child: letters,
      );
    }

    // توهّج دافئ خفيف خلف الكلمة
    return Stack(
      alignment: Alignment.center,
      children: [
        if (letterOpacity.last > 0.4)
          Opacity(
            opacity: 0.35,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Text(
                word,
                style: const TextStyle(
                  fontFamily: 'Alexandria',
                  fontSize: 34,
                  letterSpacing: 2,
                  color: AppPalette.goldMetal,
                ),
              ),
            ),
          ),
        letters,
      ],
    );
  }
}

/// الخط الشعري الآرت ديكو: يتمدد من المنتصف للطرفين ومعيّن في الوسط.
class _DecoLinePainter extends CustomPainter {
  final double progress;
  final Color color;

  _DecoLinePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    final centerX = size.width / 2;
    final y = size.height / 2;
    final half = (size.width / 2) * progress;

    canvas.drawLine(
      Offset(centerX - half, y),
      Offset(centerX + half, y),
      paint,
    );

    // المعيّن في المنتصف
    if (progress > 0.4) {
      final d = 5.0 * ((progress - 0.4) / 0.6).clamp(0.0, 1.0);
      final path = Path()
        ..moveTo(centerX, y - d)
        ..lineTo(centerX + d, y)
        ..lineTo(centerX, y + d)
        ..lineTo(centerX - d, y)
        ..close();
      canvas.drawPath(path, paint..style = PaintingStyle.fill);
    }
  }

  @override
  bool shouldRepaint(_DecoLinePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
