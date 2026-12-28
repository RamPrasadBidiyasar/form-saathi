import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// Cross-fades between children with a small upward slide.
/// Used when a tool moves from "choose a file" to "working" and back.
class FadeSwitch extends StatelessWidget {
  const FadeSwitch({super.key, required this.child, this.duration = Motion.medium, this.alignment = Alignment.topCenter});
  final Widget child;
  final Duration duration;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.of(context, duration),
      switchInCurve: Motion.curve,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(alignment: alignment, children: [...previous, ?current]),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.02), end: Offset.zero).animate(anim),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Fades and lifts a child in once, after [delay]. Used for staggered lists.
class EnterFade extends StatefulWidget {
  const EnterFade({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;

  @override
  State<EnterFade> createState() => _EnterFadeState();
}

class _EnterFadeState extends State<EnterFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.medium);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.of(context, Motion.medium) == Duration.zero) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: _c, curve: Motion.curve);
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(a),
        child: widget.child,
      ),
    );
  }
}

/// Counts smoothly from the previous value to [value]. For sizes like "68 KB".
class CountText extends StatelessWidget {
  const CountText({super.key, required this.value, required this.format, this.style});
  final double value;
  final String Function(double) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: Motion.of(context, Motion.page),
      curve: Motion.curve,
      builder: (_, v, _) => Text(format(v), style: style),
    );
  }
}

/// A soft pulsing block that stands in for a picture still being made,
/// instead of a spinner.
class LoadingBlock extends StatefulWidget {
  const LoadingBlock({super.key, this.radius = Radii.s});
  final double radius;

  @override
  State<LoadingBlock> createState() => _LoadingBlockState();
}

class _LoadingBlockState extends State<LoadingBlock> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.of(context, Motion.fast) == Duration.zero) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, _) => DecoratedBox(
          decoration: BoxDecoration(
            color: Color.lerp(c.surface, c.rule, Curves.easeInOut.transform(_a.value) * 0.7),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}
