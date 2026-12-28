import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../i18n.dart';
import 'motion.dart';

/// The shared four-step frame every tool uses:
/// choose → arrange → check → finish.
class ToolScaffold extends StatelessWidget {
  const ToolScaffold({
    super.key,
    required this.title,
    required this.step,
    required this.body,
    this.bottom,
    this.actions = const [],
    this.showSteps = true,
    this.maxWidth = 980,
  });

  final String title;

  /// 0 choose, 1 arrange, 2 check, 3 finish.
  final int step;
  final Widget body;
  final Widget? bottom;
  final List<Widget> actions;
  final bool showSteps;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final wide = Breakpoints.isWide(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        automaticallyImplyLeading: !wide,
        actions: [
          ...actions,
          const SizedBox(width: Space.s),
        ],
        bottom: showSteps
            ? PreferredSize(
                preferredSize: const Size.fromHeight(40),
                child: StepIndicator(step: step),
              )
            : null,
      ),
      body: SafeArea(
        top: false,
        bottom: bottom == null,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: body,
          ),
        ),
      ),
      bottomNavigationBar: bottom == null ? null : AnimatedSize(duration: Motion.of(context, Motion.medium), curve: Motion.curve, child: bottom),
    );
  }
}

class StepIndicator extends StatelessWidget {
  const StepIndicator({super.key, required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    final labels = [context.tr('चुनें', 'Choose'), context.tr('सेट करें', 'Arrange'), context.tr('जाँचें', 'Check'), context.tr('सेव', 'Finish')];
    final c = context.fs;
    final d = Motion.of(context, Motion.medium);
    Widget dot(int i) {
      final done = i < step, now = i == step;
      return AnimatedContainer(
        duration: d,
        curve: Motion.curve,
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done || now ? c.blue : c.bg,
          border: Border.all(color: done || now ? c.blue : c.rule, width: 1.5),
        ),
        child: done
            ? Icon(Icons.check_rounded, size: 13, color: c.onBlue)
            : Text(
                '${i + 1}',
                style: context.text.labelSmall?.copyWith(color: now ? c.onBlue : c.muted, fontWeight: FontWeight.w800, height: 1),
              ),
      );
    }

    return Semantics(
      label: context.tr('चरण ${step + 1} / 4: ${labels[step]}', 'Step ${step + 1} of 4: ${labels[step]}'),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s + 2),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++) ...[
              if (i > 0)
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(1),
                    child: Stack(
                      children: [
                        Container(height: 2, margin: const EdgeInsets.symmetric(horizontal: 6), color: c.rule),
                        AnimatedFractionallySizedBox(
                          duration: d,
                          curve: Motion.curve,
                          widthFactor: i <= step ? 1 : 0,
                          child: Container(height: 2, margin: const EdgeInsets.symmetric(horizontal: 6), color: c.blue),
                        ),
                      ],
                    ),
                  ),
                ),
              dot(i),
              const SizedBox(width: 5),
              AnimatedDefaultTextStyle(
                duration: d,
                style: context.text.labelMedium!.copyWith(
                  color: i == step ? c.ink : (i < step ? c.ink : c.muted),
                  fontWeight: i == step ? FontWeight.w800 : FontWeight.w600,
                ),
                child: Text(labels[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bottom bar with the main action within thumb reach.
class ActionBar extends StatelessWidget {
  const ActionBar({super.key, required this.primary, this.secondary, this.info});
  final Widget primary;
  final Widget? secondary;
  final Widget? info;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.bg,
        border: Border(top: BorderSide(color: c.rule)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.m),
          child: Row(
            children: [
              if (info != null) ...[Expanded(child: info!), const SizedBox(width: Space.m)],
              if (secondary != null) ...[secondary!, const SizedBox(width: Space.s)],
              if (info == null) Expanded(child: primary) else primary,
            ],
          ),
        ),
      ),
    );
  }
}

/// A labelled group of options.
class Section extends StatelessWidget {
  const Section({super.key, required this.label, required this.child, this.help});
  final String label;
  final String? help;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.text.labelMedium),
          const SizedBox(height: Space.s),
          child,
          if (help != null) ...[const SizedBox(height: 6), Text(help!, style: context.text.bodySmall)],
        ],
      ),
    );
  }
}

/// A switch row with a title and optional help line.
class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.title, required this.value, required this.onChanged, this.help});
  final String title;
  final String? help;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        borderRadius: Radii.md,
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleSmall),
                    if (help != null) Text(help!, style: context.text.bodySmall),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small numeric field with a unit suffix.
class NumberField extends StatelessWidget {
  const NumberField({super.key, required this.label, required this.controller, this.suffix, this.onChanged, this.decimal = false});
  final String label;
  final String? suffix;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool decimal;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      style: context.text.bodyLarge,
      decoration: InputDecoration(labelText: label, suffixText: suffix),
    );
  }
}

/// The square tinted icon used in tool rows and headers.
class ToolIcon extends StatelessWidget {
  const ToolIcon(this.icon, {super.key, this.size = 40, this.selected = false});
  final IconData icon;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      width: size,
      height: size,
      decoration: BoxDecoration(color: selected ? c.blue : c.blueSoft, borderRadius: BorderRadius.circular(size * 0.26)),
      child: Icon(icon, size: size * 0.52, color: selected ? c.onBlue : c.blue),
    );
  }
}

/// A muted, centred message for empty lists.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xxl),
        child: EnterFade(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ToolIcon(icon, size: 56),
              const SizedBox(height: Space.l),
              Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
              if (body != null) ...[const SizedBox(height: Space.s), Text(body!, style: context.text.bodySmall, textAlign: TextAlign.center)],
              if (action != null) ...[const SizedBox(height: Space.l), action!],
            ],
          ),
        ),
      ),
    );
  }
}
