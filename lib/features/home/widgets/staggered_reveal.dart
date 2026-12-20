import 'package:flutter/material.dart';

/// حركة دخول متدرجة (Staggered Reveal):
/// كل قسم يظهر بحركة fade + slide + scale واضحة بعد القسم اللي قبله.
/// المدد والتدرج مقصودان محسوسين بالعين (طلب أحمد 2026-12-21:
/// النسخة الخفيفة 420ms/انزلاق 5% لم تكن محسوسة أصلًا).
class StaggeredReveal extends StatefulWidget {
  final Widget child;
  final int index;

  const StaggeredReveal({
    super.key,
    required this.child,
    this.index = 0,
  });

  @override
  State<StaggeredReveal> createState() => _StaggeredRevealState();
}

class _StaggeredRevealState extends State<StaggeredReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );

    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );

    _opacity = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.16),
      end: Offset.zero,
    ).animate(curved);
    _scale = Tween<double>(begin: 0.94, end: 1).animate(curved);

    _scheduleStart();
  }

  bool _routeWasCurrent = false;

  void _scheduleStart() {
    final delay = widget.index * 90;
    Future.delayed(Duration(milliseconds: delay > 450 ? 450 : delay), () {
      if (mounted) _controller.forward(from: 0);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // إعادة الحركة عند عودة الشاشة للواجهة بعد إغلاق شاشة فوقها،
    // حتى لا تنتهي الحركة أثناء الانتقال أو خلف شاشة أخرى فلا تُرى.
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (isCurrent && !_routeWasCurrent && _controller.isCompleted) {
      _controller.reset();
      _scheduleStart();
    }
    _routeWasCurrent = isCurrent;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: ScaleTransition(
          scale: _scale,
          child: widget.child,
        ),
      ),
    );
  }
}

/// حركة ضغط محسوسة: العنصر يصغر قليلًا أثناء اللمس ويرجع عند الرفع.
/// Listener بدل GestureDetector حتى لا ينافس InkWell على الإيماءة —
/// الضغطة والهابتيك يصلان للعنصر الأصلي كما هما.
class PressScale extends StatefulWidget {
  final Widget child;
  final double pressedScale;

  const PressScale({
    super.key,
    required this.child,
    this.pressedScale = 0.88,
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
