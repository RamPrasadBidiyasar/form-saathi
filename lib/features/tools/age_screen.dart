import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/i18n.dart';
import '../../core/ops/small_ops.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tool_scaffold.dart';

/// Age on a cut-off date, as recruitment notices ask for.
class AgeScreen extends StatefulWidget {
  const AgeScreen({super.key});

  @override
  State<AgeScreen> createState() => _AgeScreenState();
}

final _fmt = DateFormat('dd-MM-yyyy');

DateTime? _parse(String s) {
  final m = RegExp(r'^\s*(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})\s*$').firstMatch(s);
  if (m == null) return null;
  final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
  final dt = DateTime(y, mo, d);
  return (dt.day == d && dt.month == mo && dt.year == y) ? dt : null;
}

class _AgeScreenState extends State<AgeScreen> {
  final _dob = TextEditingController();
  final _asOf = TextEditingController(text: _fmt.format(DateTime.now()));
  final _min = TextEditingController();
  final _max = TextEditingController();

  @override
  void initState() {
    super.initState();
    for (final c in [_dob, _asOf, _min, _max]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_dob, _asOf, _min, _max]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(TextEditingController c, {DateTime? initial}) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _parse(c.text) ?? initial ?? now,
      firstDate: DateTime(1920),
      lastDate: DateTime(now.year + 5),
      initialEntryMode: DatePickerEntryMode.calendar,
    );
    if (d != null) c.text = _fmt.format(d);
  }

  Widget _dateField(TextEditingController c, String label, {DateTime? initial}) => TextField(
    controller: c,
    keyboardType: TextInputType.datetime,
    style: context.text.bodyLarge,
    decoration: InputDecoration(
      labelText: label,
      hintText: 'DD-MM-YYYY',
      errorText: c.text.isNotEmpty && _parse(c.text) == null ? context.tr('तारीख DD-MM-YYYY में लिखें', 'Write the date as DD-MM-YYYY') : null,
      suffixIcon: IconButton(
        tooltip: context.tr('कैलेंडर', 'Calendar'),
        icon: const Icon(Icons.calendar_month_outlined),
        onPressed: () => _pick(c, initial: initial),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final dob = _parse(_dob.text), asOf = _parse(_asOf.text);
    final age = dob != null && asOf != null ? ageOn(dob, asOf) : null;
    final minA = int.tryParse(_min.text), maxA = int.tryParse(_max.text);
    bool? eligible;
    if (age != null && (minA != null || maxA != null)) {
      // Eligible when at least min completed years and not past max.
      final aboveMin = minA == null || age.years >= minA;
      final belowMax = maxA == null || age.years < maxA || (age.years == maxA && age.months == 0 && age.days == 0);
      eligible = aboveMin && belowMax;
    }
    final now = DateTime.now();
    final nextJan = DateTime(now.month == 1 && now.day == 1 ? now.year : now.year + 1, 1, 1);

    final result = Container(
      padding: const EdgeInsets.all(Space.xl),
      decoration: BoxDecoration(color: c.surface, borderRadius: Radii.lg),
      child: FadeSwitch(
        child: age == null
            ? Text(
                key: const ValueKey('none'),
                context.tr('जन्म तिथि लिखें', 'Enter the date of birth'),
                style: context.text.titleMedium?.copyWith(color: c.muted),
              )
            : Column(
                key: const ValueKey('age'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('${_asOf.text} को आयु', 'Age on ${_asOf.text}'), style: context.text.labelMedium),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: Space.m,
                    children: [
                      for (final (v, hi, en) in [(age.years, 'वर्ष', 'years'), (age.months, 'माह', 'months'), (age.days, 'दिन', 'days')])
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            CountText(value: v.toDouble(), format: (x) => '${x.round()}', style: context.text.headlineLarge),
                            const SizedBox(width: 4),
                            Text(context.tr(hi, en), style: context.text.titleSmall),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.s),
                  Text(
                    context.tr(
                      'कुल ${NumberFormat.decimalPattern('en_IN').format(age.totalDays)} दिन',
                      '${NumberFormat.decimalPattern('en_IN').format(age.totalDays)} days in all',
                    ),
                    style: context.text.bodySmall,
                  ),
                  if (eligible != null) ...[
                    const SizedBox(height: Space.m),
                    AnimatedContainer(
                      duration: Motion.of(context, Motion.medium),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: eligible ? c.marigoldSoft : c.dangerSoft, borderRadius: Radii.sm),
                      child: Text(
                        eligible
                            ? context.tr('आयु सीमा में है', 'Within the age limit')
                            : context.tr('आयु सीमा से बाहर (छूट नियम अलग से देखें)', 'Outside the age limit (check relaxation rules)'),
                        style: context.text.titleSmall?.copyWith(color: eligible ? c.onMarigoldSoft : c.danger),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );

    return ToolScaffold(
      title: context.tr('आयु गणना', 'Age calculator'),
      step: 0,
      showSteps: false,
      body: ListView(
        padding: const EdgeInsets.all(Space.l),
        children: [
          result,
          const SizedBox(height: Space.xl),
          _dateField(_dob, context.tr('जन्म तिथि', 'Date of birth'), initial: DateTime(now.year - 22)),
          const SizedBox(height: Space.l),
          _dateField(_asOf, context.tr('किस तारीख को (कट-ऑफ़)', 'As on (cut-off date)')),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            children: [
              ActionChip(label: Text(context.tr('आज', 'Today')), onPressed: () => _asOf.text = _fmt.format(now)),
              ActionChip(label: Text('01-01-${nextJan.year}'), onPressed: () => _asOf.text = _fmt.format(nextJan)),
            ],
          ),
          const SizedBox(height: Space.xl),
          Section(
            label: context.tr('आयु सीमा (चाहें तो)', 'Age limit (optional)'),
            child: Row(
              children: [
                Expanded(
                  child: NumberField(label: context.tr('कम से कम', 'Minimum'), controller: _min, suffix: context.tr('वर्ष', 'yrs')),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  child: NumberField(label: context.tr('अधिकतम', 'Maximum'), controller: _max, suffix: context.tr('वर्ष', 'yrs')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
